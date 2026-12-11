"""Run with `python -m unittest` in this folder; needs nothing installed."""

import io
import unittest
import zipfile

import runner


def office(parts):
    out = io.BytesIO()
    with zipfile.ZipFile(out, 'w') as archive:
        for name, text in {'[Content_Types].xml': '<Types/>', **parts}.items():
            archive.writestr(name, text)
    return out.getvalue()


BOOK = (
    '<workbook><sheets><sheet name="Sales &amp; costs" sheetId="1"/>'
    '<sheet name="Lists" sheetId="2" state="hidden"/>'
    '<sheet name="Data" sheetId="3"/></sheets></workbook>'
)


class CheckFile(unittest.TestCase):
    def refused(self, ext, data, words):
        with self.assertRaisesRegex(runner.BadDocument, words):
            runner.check_file(ext, data)

    def test_takes_a_plain_file(self):
        runner.check_file('xlsx', office({'xl/workbook.xml': BOOK}))

    def test_refuses_what_is_not_the_asked_for_file(self):
        self.refused('xlsx', b'', 'empty')
        self.refused('xlsx', b'PK\x03\x04 nonsense', 'not a valid')
        self.refused('docx', office({'xl/workbook.xml': BOOK}), 'not a valid')

    def test_refuses_macros(self):
        self.refused(
            'xlsx', office({'xl/workbook.xml': BOOK, 'xl/vbaProject.bin': 'x'}), 'macros')

    def test_refuses_content_from_outside_but_allows_links(self):
        link = '<Relationship Type="http://x/relationships/{}" Target="https://a.b" TargetMode="External"/>'
        runner.check_file('docx', office({
            'word/document.xml': '<w:document/>',
            'word/_rels/document.xml.rels': link.format('hyperlink'),
        }))
        for kind in ('attachedTemplate', 'image'):
            self.refused('docx', office({
                'word/document.xml': '<w:document/>',
                'word/_rels/settings.xml.rels': link.format(kind),
            }), 'outside')


class Facts(unittest.TestCase):
    def test_counts_a_workbook(self):
        archive = runner.check_file('xlsx', office({
            'xl/workbook.xml': BOOK,
            'xl/worksheets/sheet1.xml': '<c><f>SUM(A1)</f></c><c><f t="shared">A1</f></c>',
            'xl/charts/chart1.xml': '<c/>',
            'xl/charts/style1.xml': '<c/>',
        }))
        self.assertEqual(
            runner.count_facts('xlsx', archive),
            {'sheets': 1, 'charts': 1, 'tables': 0, 'formulas': 2})

    def test_names_pages_after_the_visible_sheets(self):
        archive = runner.check_file('xlsx', office({'xl/workbook.xml': BOOK}))
        self.assertEqual(runner.page_names('xlsx', archive, 2), ['Sales & costs', 'Data'])
        self.assertEqual(runner.page_names('xlsx', archive, 1), ['Sheet 1'])
        self.assertEqual(runner.page_names('pptx', archive, 2), ['Slide 1', 'Slide 2'])


class ScriptError(unittest.TestCase):
    def test_names_the_line_and_the_error(self):
        self.assertEqual(
            runner.script_error(
                'Traceback (most recent call last):\n'
                '  File "/work/abc/build.py", line 12, in <module>\n'
                '    main()\n'
                '  File "/usr/lib/python3/site-packages/pptx/api.py", line 90, in x\n'
                "KeyError: 'blue'\n"),
            "The script failed at line 12: KeyError: 'blue'")
        self.assertIn('without saying why', runner.script_error(''))

    def test_keeps_the_last_traceback_with_short_paths(self):
        trace = runner.script_trace(
            'some print output\n'
            'Traceback (most recent call last):\n'
            '  File "/work/abc123/build.py", line 650, in <module>\n'
            '    row = table.rows[9]\n'
            '  File "/usr/local/lib/python3.13/site-packages/docx/table.py", line 4, in f\n'
            'IndexError: list index out of range\n')
        self.assertTrue(trace.startswith('Traceback'))
        self.assertIn('File "build.py", line 650', trace)
        self.assertIn('File "docx/table.py", line 4', trace)
        self.assertNotIn('print output', trace)
        self.assertEqual(runner.script_trace('no traceback here'), '')


if __name__ == '__main__':
    unittest.main()
