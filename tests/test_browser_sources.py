import hashlib
import json
import sys
import tempfile
import unittest
import zipfile
from pathlib import Path
sys.path.insert(0, str(Path(__file__).resolve().parent.parent / 'scripts'))
import browser_sources
import expansion


class BrowserSourcesTest(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory()
        self.root = Path(self.tmp.name)
        self.archive = self.root / 'data/originals/browser/source.zip'
        self.archive.parent.mkdir(parents=True)
        with zipfile.ZipFile(self.archive, 'w') as z:
            z.writestr('fixture.pdf', b'%PDF-original')
        self.sha = hashlib.sha256(self.archive.read_bytes()).hexdigest()
        self.row = dict(examType='national', year=2023, sourceUrl='https://gongmuwon.gosi.kr/official-notice',
                        collectionMethod='official-browser', downloadVerified=True, filename='official.zip',
                        termsNote='review pending', reusePermissionConfirmed=False, path='data/originals/browser/source.zip',
                        sha256=self.sha, bytes=self.archive.stat().st_size)

    def tearDown(self):
        self.tmp.cleanup()

    def test_booklet_and_separate_exam_variant_survive_inventory(self):
        self.row.update(booklet='마',examVariant='additional-recruitment')
        self.fixtures()
        row, = browser_sources.inventory(self.root)
        self.assertEqual(row['sourceBooklet'],'마')
        self.assertEqual(row['sourceExamVariant'],'additional-recruitment')

    def fixtures(self):
        original = self.root / 'data/originals/archives' / self.sha / 'source.pdf'
        original.parent.mkdir(parents=True)
        original.write_bytes(b'%PDF-original')
        member = dict(archiveMember='fixture.pdf', displayName='응용역학개론-나.pdf',
                      path=original.relative_to(self.root).as_posix(), sha256=hashlib.sha256(original.read_bytes()).hexdigest())
        (original.parent / 'index.json').write_text(json.dumps([member]), encoding='utf8')
        for name, content in [('data/imports/browser-archives.json', dict(archives=[self.row])),
                              ('data/curriculum.json', dict(subjects=[dict(id='mechanics', name='응용역학개론')]))]:
            target = self.root / name
            target.parent.mkdir(parents=True, exist_ok=True)
            target.write_text(json.dumps(content), encoding='utf8')
        return member, original

    def test_inventory_preserves_browser_originals_and_draft_state_during_portal_refresh(self):
        member, _ = self.fixtures()
        old = dict(member, status='extracted-review-required', candidateQuestions=20, candidateFile='data/staging/draft.json')
        rows = browser_sources.inventory(self.root, {member['path']: old})
        self.assertEqual(rows[0]['subjectId'], 'mechanics')
        self.assertEqual(rows[0]['candidateQuestions'], 20)
        self.assertFalse(rows[0]['reusePermissionConfirmed'])
        self.assertNotIn('publishReady', rows[0])
        source = self.root / 'data/expansion/sources.json'
        source.parent.mkdir(parents=True)
        source.write_text(json.dumps(dict(entries=rows)), encoding='utf8')
        self.assertEqual(expansion.inventory([], self.root), rows)
        self.assertEqual(expansion.inventory([], self.root), rows)

    def test_changed_original_or_nonofficial_source_is_rejected_without_overwrite(self):
        self.fixtures()
        with self.assertRaises(ValueError):
            browser_sources.verify_archive(dict(self.row, sourceUrl='https://example.org/file'), self.root)
        self.archive.write_bytes(b'changed original')
        with self.assertRaises(ValueError):
            browser_sources.verify_archive(self.row, self.root)
        self.assertEqual(self.archive.read_bytes(), b'changed original')

    def test_custom_browser_manifest_is_retained_on_future_inventory(self):
        self.fixtures()
        default = self.root / 'data/imports/browser-archives.json'
        custom = self.root / 'data/imports/manual.json'
        default.rename(custom)
        rows = browser_sources.inventory(self.root, manifest='data/imports/manual.json')
        source = self.root / 'data/expansion/sources.json'
        source.parent.mkdir(parents=True)
        source.write_text(json.dumps(dict(entries=rows)), encoding='utf8')
        self.assertEqual(expansion.inventory([], self.root), rows)
        custom.rename(default)
        with self.assertRaises(ValueError):
            expansion.inventory([], self.root)

    def test_forged_member_and_unsafe_paths_are_rejected(self):
        member, original = self.fixtures()
        original.write_bytes(b'forged')
        member['sha256'] = hashlib.sha256(b'forged').hexdigest()
        (original.parent / 'index.json').write_text(json.dumps([member]), encoding='utf8')
        with self.assertRaisesRegex(ValueError, 'archive member'):
            browser_sources.inventory(self.root)
        for path in ['../source.zip', '/tmp/source.zip', 'data/inbox/../../source.zip']:
            with self.assertRaises(ValueError):
                browser_sources.source_path(self.root, path)

    def test_legacy_question_prefix_retains_all_original_tokens(self):
        from hwpx import split_questions, plain
        blocks = []
        for n in range(1, 21):
            blocks.append([dict(type='text', text=f'문  {n}. original {n}')])
            blocks.extend([[dict(type='text', text=mark + ' option')] for mark in '①②③④'])
        preamble, rows, issues = split_questions(blocks)
        self.assertEqual(issues, [])
        self.assertEqual(preamble, [])
        self.assertEqual([r['number'] for r in rows], list(range(1, 21)))
        result = [b for r in rows for group in [r['promptBlocks']] + [o['blocks'] for o in r['options']] for b in group]
        self.assertEqual(''.join(map(plain, blocks)), ''.join(map(plain, result)))

    def test_companion_pdf_does_not_become_a_second_question_candidate(self):
        from unittest.mock import patch
        member, _ = self.fixtures()
        with patch.object(expansion.pipeline, 'extract') as parser:
            rows = expansion.extract([dict(member, sourceRole='original-pdf-companion')], root=self.root)
            parser.assert_not_called()
        self.assertEqual(rows[0]['status'], 'companion-original-preserved')
        self.assertNotIn('candidateQuestions', rows[0])
