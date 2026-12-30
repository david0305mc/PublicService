import importlib.util
import io
from pathlib import Path
import unittest

from PIL import Image

ROOT = Path(__file__).resolve().parent.parent
spec = importlib.util.spec_from_file_location('optimize', ROOT / 'scripts/optimize-mobile-images.py')
optimize = importlib.util.module_from_spec(spec)
spec.loader.exec_module(optimize)


def encoded(image, **options):
    output = io.BytesIO()
    image.save(output, 'WEBP', **options)
    return output.getvalue()


class OptimizeMobileImagesTests(unittest.TestCase):
    gray = Image.linear_gradient('L').convert('RGB')
    colour = Image.new('RGB', (40, 40), (200, 30, 30))

    def method(self, image, path='images/national/a.webp', digest='x', **options):
        return optimize.method_for(path, digest, encoded(image, **(options or {'lossless': True})), image)

    def test_method_depends_on_the_kind_of_image(self):
        self.assertEqual(self.method(self.gray), optimize.GRAY)
        self.assertIsNone(self.method(self.colour))
        self.assertEqual(self.method(self.colour, 'images/hann/a.webp'), optimize.PHOTO)
        self.assertIsNone(self.method(self.gray, quality=80))
        self.assertEqual(self.method(self.gray, digest=next(iter(optimize.LARGE_PHOTOS))), optimize.LARGE)

    def test_gray_copy_has_sixteen_levels_and_the_same_size(self):
        copy = Image.open(io.BytesIO(optimize.encode(self.gray, optimize.GRAY))).convert('RGB')
        self.assertEqual(len(copy.getcolors()), 16)
        self.assertIsNone(optimize.problem(self.gray, copy, optimize.GRAY))
        self.assertLessEqual(max(abs(a - b) for a, b in zip(self.gray.tobytes(), copy.tobytes())), 8)
        self.assertIsNotNone(optimize.problem(self.gray, self.gray, optimize.GRAY))
        self.assertIsNotNone(optimize.problem(self.gray, copy.resize((128, 128)), optimize.PHOTO))


if __name__ == '__main__':
    unittest.main()
