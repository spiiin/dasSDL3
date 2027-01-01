"""The registration parts the binding generators mark, without SDL or Clang."""
import importlib.util
from pathlib import Path
import subprocess
import unittest


ROOT = Path(__file__).resolve().parents[1]
spec = importlib.util.spec_from_file_location(
    'generate_bindings', ROOT / 'tools/generate_bindings.py')
bindings = importlib.util.module_from_spec(spec)
spec.loader.exec_module(bindings)


class BindingsTest(unittest.TestCase):
    def test_the_parts_together_register_everything_in_order(self):
        registrations = ''.join(
            f'static_assert(N{n} == {n});\naddConstant(N{n});\n'
            for n in range(20)) + ''.join(
            f'// void ({n})\nmakeExtern(f{n})\n\t->add(N);\n'
            for n in range(13))
        text = bindings.registration_parts(registrations)

        def compiled(*defined):
            return subprocess.run(
                ['c++', '-E', '-P', '-x', 'c++', *defined, '-'], input=text,
                capture_output=True, text=True, check=True).stdout.split()

        parts = [compiled(f'-DDASSDL3_REGISTRATION_PART={n}')
                 for n in range(bindings.REGISTRATION_PARTS)]
        self.assertTrue(all(parts))
        self.assertEqual(sum(parts, []), compiled())
        self.assertEqual(
            compiled(), [word for line in registrations.splitlines()
                         if not line.startswith('//') for word in line.split()])


if __name__ == '__main__':
    unittest.main()
