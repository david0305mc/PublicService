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


    def test_exam_policy_keeps_text_and_protects_excluded_paths(self):
        for prefix in ['psat5', 'hann']:
            with self.assertRaises(ValueError):
                optimize.category_for(f'images/{prefix}/a.webp', 'x', 'exam.pdf')
        for subject, file, expected in [('electronics', 'a.hwpx', 'technical'),
                                        ('algorithms', 'a.hwp', 'diagram'),
                                        ('mechanics', 'a.pdf', 'text')]:
            self.assertEqual(optimize.category_for(
                f'images/national/2024/{subject}/a.webp', 'x', file), expected)
        for kind, width in [('technical', 960), ('diagram', 800), ('text', 1600), ('photo', 640)]:
            pixels, _ = optimize.exam_pixels(self.gray.resize((1600, 800)), kind)
            self.assertEqual(pixels.size, (width, width//2))
            tiny, _ = optimize.exam_pixels(self.colour, kind)
            self.assertEqual(tiny.size, self.colour.size)

    def test_exam_gray_preserves_faint_rules_and_color(self):
        pixels, method = optimize.exam_pixels(self.gray, 'text')
        self.assertEqual(method, 'exam-gray')
        self.assertEqual(len(pixels.getcolors()), 8)
        for v in range(256):
            self.assertEqual(optimize.TONES[v] == 255, optimize.LEVELS[v] == 255)
            self.assertEqual(optimize.TONES[v] == 0, optimize.LEVELS[v] == 0)
        pixels, method = optimize.exam_pixels(self.colour, 'technical')
        self.assertEqual(method, 'exam-color')
        self.assertEqual(pixels.tobytes(), self.colour.tobytes())


if __name__ == '__main__':
    unittest.main()
