"""Build a mobile consumer, then relink its host against unchanged archives."""

import argparse
import hashlib
import json
import os
from pathlib import Path
import shutil
import subprocess


ROOT = Path(__file__).resolve().parents[1]


def run(*command):
    print('+', *map(str, command), flush=True)
    subprocess.run(list(map(str, command)), check=True)


def archives(build):
    reply = build / '.cmake/api/v1/reply'
    index = json.loads(max(reply.glob('index-*.json')).read_text())
    model = index['reply']['codemodel-v2']['jsonFile']
    model = json.loads((reply / model).read_text())
    result = {}
    for config in model['configurations']:
        for entry in config['targets']:
            target = json.loads((reply / entry['jsonFile']).read_text())
            if target['type'] == 'STATIC_LIBRARY':
                for artifact in target['artifacts']:
                    path = (build / artifact['path']).resolve()
                    assert build in path.parents, (
                        f"{config['name']} {target['name']} escapes: {path}")
                    result[target['name']] = path
    assert 'libDaScript' in result, result
    return result


def fingerprints(directory):
    return {path: hashlib.sha256(path.read_bytes()).hexdigest()
            for path in directory.rglob('*.a')}


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--dascript', required=True, type=Path)
    parser.add_argument('--sdl', required=True, type=Path)
    parser.add_argument('--build', required=True, type=Path)
    parser.add_argument('--platform', choices=['android', 'ios'],
                        default='android')
    parser.add_argument('--ndk', type=Path)
    parser.add_argument('--jobs', type=int, default=os.cpu_count())
    parser.add_argument('--host-option', action='append', default=[])
    parser.add_argument('--target-option', action='append', default=[])
    parser.add_argument('--configure-only', action='store_true')
    args = parser.parse_args()
    work = args.build.resolve()
    source = args.dascript.resolve()
    host = work / 'host'
    mobile = work / args.platform
    common = ['-DCMAKE_BUILD_TYPE=Release',
              f'-DDASSDL3_DASCRIPT_SOURCE_DIR={source}',
              f'-DFETCHCONTENT_SOURCE_DIR_SDL3={args.sdl.resolve()}',
              '-DDAS_STBIMAGE_DISABLED=OFF']
    if args.platform == 'android':
        assert args.ndk, '--ndk is required for Android'
        emitter = 'dasSDL3_android_aot_tool'
        host_options = ['-DBUILD_TESTING=OFF',
                        '-DDASSDL3_BUILD_ANDROID_AOT_TOOL=ON']
        target_options = [
            f'-DCMAKE_TOOLCHAIN_FILE={args.ndk.resolve()}'
            '/build/cmake/android.toolchain.cmake',
            '-DANDROID_ABI=arm64-v8a', '-DANDROID_PLATFORM=android-28',
            '-DANDROID_STL=c++_shared']
        consumer = 'android_consumer'
        tool_option = 'DASSDL3_HOST_AOT_TOOL'
    else:
        emitter = 'dasSDL3_macos_aot_tool'
        host_options = ['-DBUILD_TESTING=ON']
        target_options = ['-DCMAKE_SYSTEM_NAME=iOS',
                          '-DCMAKE_OSX_SYSROOT=iphonesimulator',
                          '-DCMAKE_OSX_ARCHITECTURES=arm64',
                          '-DCMAKE_OSX_DEPLOYMENT_TARGET=15.0',
                          '-DCMAKE_XCODE_ATTRIBUTE_CODE_SIGNING_ALLOWED=NO']
        consumer = 'HelloDasSDL3'
        tool_option = 'DASSDL3_IOS_AOT_TOOL'
    # An optional module of daScript's, which dasSDL3 does not enable itself.
    module = 'libDasModuleStbImage'
    tool = host / 'bin' / (emitter + ('.exe' if os.name == 'nt' else ''))
    if args.configure_only:
        tool = Path(shutil.which('cmake'))
    else:
        run('cmake', '-S', ROOT, '-B', host, '-G', 'Ninja', *common,
            *host_options, *args.host_option)
        run('cmake', '--build', host, '--target', emitter,
            '--parallel', args.jobs)
    before = fingerprints(source / 'lib')
    query = mobile / '.cmake/api/v1/query'
    query.mkdir(parents=True, exist_ok=True)
    (query / 'codemodel-v2').touch()
    run('cmake', '-S', ROOT / 'examples' / (args.platform + '-consumer'),
        '-B', mobile, '-G', 'Ninja', *common, *target_options,
        f'-D{tool_option}={tool}', *args.target_option)
    libraries = archives(mobile)
    assert module in libraries, libraries
    print(f'PASS: {len(libraries)} mobile archive paths', flush=True)
    if args.configure_only:
        return
    run('cmake', '--build', mobile, '--target', consumer, module,
        '--parallel', args.jobs)
    assert before == fingerprints(source / 'lib'), 'Host archives changed'
    tool.unlink()
    run('cmake', '--build', host, '--target', emitter,
        '--parallel', args.jobs)
    assert before == fingerprints(source / 'lib'), 'Host archives rebuilt'
    run(tool, ROOT / 'examples' / (args.platform + '-consumer/hello.das'),
        work / 'relinked.aot.cpp')
    print('PASS: mobile consumer and host relink; host archives unchanged',
          flush=True)


if __name__ == '__main__':
    main()
