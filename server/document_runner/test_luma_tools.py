"""Run with `python -m unittest` in this folder. Building files needs the
packages from requirements.txt; those tests are skipped without them."""

import importlib.util
import tempfile
import unittest
from pathlib import Path

import luma_tools

PACKAGES = all(importlib.util.find_spec(m) for m in ('pptx', 'docx', 'xlsxwriter', 'openpyxl', 'PIL', 'matplotlib'))
THEME = {'colors': [{'name': 'navy', 'value': '#0B1D3A'}, {'name': 'coral', 'value': 'FF5A36'}, {'name': 'sand', 'value': '#F5EFE3'}],
         'heading_font': 'cambria', 'body_font': 'Calibri'}


class Reading(unittest.TestCase):
    def test_colours(self):
        theme = luma_tools.Theme(THEME)
        self.assertEqual(theme.color('Navy', 'x'), ('0B1D3A', 1.0))
        self.assertEqual(theme.color('#f00', 'x'), ('FF0000', 1.0))
        self.assertAlmostEqual(theme.color('#FF000080', 'x')[1], .5, 2)
        self.assertIsNone(theme.color('none', 'x'))
        self.assertEqual(theme.heading, 'Cambria')
        with self.assertRaisesRegex(luma_tools.ToolError, 'navy, coral, sand'):
            theme.color('teal', 'x')

    def test_defaults_come_from_the_theme(self):
        theme = luma_tools.Theme(THEME)
        self.assertEqual(theme.pick('primary'), '0B1D3A')
        self.assertEqual(theme.pick('accent', 'primary'), 'FF5A36')
        self.assertEqual(theme.pick('surface'), 'F5EFE3')

    def test_gradients_and_pairs(self):
        theme = luma_tools.Theme(THEME)
        self.assertEqual(luma_tools.fill_of('navy > coral @ 45', theme, 'x')[3], 45)
        self.assertEqual(luma_tools.pairs('A=3, B:D=14', 'x'), {'A': '3', 'B:D': '14'})
        with self.assertRaises(luma_tools.ToolError):
            luma_tools.pairs('A:3', 'x')

    def test_runs(self):
        self.assertEqual(luma_tools.runs_of('a **b** 2*3*4', 'x'),
                         [[{'text': 'a '}, {'text': 'b', 'bold': True}, {'text': ' 2*3*4'}]])
        self.assertEqual(luma_tools.plain('**one**\ntwo'), 'one\ntwo')

    def test_splice(self):
        items = ['a', 'b', 'c']
        self.assertEqual(luma_tools.splice(items, {'action': 'insert', 'at': 1, 'slides': ['x']}, 'slides', 'slide'), [1])
        luma_tools.splice(items, {'action': 'replace', 'at': 0, 'count': 2, 'slides': ['y']}, 'slides', 'slide')
        luma_tools.splice(items, {'action': 'delete', 'at': 2}, 'slides', 'slide')
        self.assertEqual(items, ['y', 'b'])
        with self.assertRaisesRegex(luma_tools.ToolError, '2 slides'):
            luma_tools.splice(items, {'action': 'replace', 'at': 2, 'slides': ['z']}, 'slides', 'slide')


@unittest.skipUnless(PACKAGES, 'needs requirements.txt')
class Building(unittest.TestCase):
    def build(self, ext, *calls):
        with tempfile.TemporaryDirectory() as folder:
            target = Path(folder) / f'output.{ext}'
            report = luma_tools.build({'theme': THEME, 'calls': list(calls)}, target)
            self.assertTrue(target.read_bytes().startswith(b'PK'))
            return report

    def test_a_new_file_is_empty(self):
        for ext in ('docx', 'xlsx', 'pptx'):
            self.assertEqual(self.build(ext)['parts'], 0)

    def test_slides(self):
        report = self.build('pptx', {'action': 'append', 'slides': [{
            'title': 'One', 'background': 'navy > coral', 'notes': 'Say it.', 'transition': 'fade', 'elements': [
                {'type': 'text', 'x': 1, 'y': 1, 'w': 2, 'h': .3, 'size': 40, 'text': 'Far too much for this box'},
                {'type': 'polygon', 'points': [[0, 0], [1, 0], [1, 1]], 'fill': 'coral', 'opacity': .5},
                {'type': 'line', 'points': [[0, 0], [3, 1]], 'arrow': True},
                {'type': 'chart', 'x': 5, 'y': 1, 'w': 4, 'h': 3, 'chart': {
                    'kind': 'doughnut', 'categories': ['a', 'b'], 'series': [{'name': 's', 'values': [1, 2]}], 'labels': True}},
                {'type': 'table', 'x': 1, 'y': 5, 'w': 6, 'h': 1.5, 'rows': [['Year', 'EUR'], ['2028', 12]]}]}]})
        self.assertEqual((report['facts']['charts'], report['facts']['notes'], report['facts']['tables']), (1, 1, 1))
        self.assertIn('needs about', report['warnings'][0])
        self.assertIn('2028', report['text'])

    def test_text_without_a_height_is_as_tall_as_it_needs(self):
        text = {'type': 'text', 'x': 1, 'y': 1, 'w': 2, 'size': 30, 'text': 'Three or four lines of this'}
        report = self.build('pptx', {'action': 'append', 'slides': [{'title': 'One', 'elements': [text]}]})
        self.assertEqual(report['warnings'], [])
        report = self.build('docx', {'action': 'append', 'blocks': [{'type': 'drawing', 'height': 4, 'elements': [text]}]})
        self.assertEqual(report['warnings'], [])
        with self.assertRaisesRegex(luma_tools.ToolError, 'h is missing'):
            self.build('pptx', {'action': 'append', 'slides': [{'title': 'One', 'elements': [{'type': 'rect', 'w': 2}]}]})

    def test_every_block(self):
        chart = {'kind': 'line', 'categories': ['a', 'b'], 'series': [{'name': 's', 'values': [1, 2]}]}
        drawing = [{'type': 'ellipse', 'x': 1, 'y': .2, 'w': 1, 'h': 1, 'fill': 'coral', 'shadow': True, 'text': 'Hi'}]
        report = self.build('docx', {'action': 'append', 'page': {'header': 'Top', 'footer': 'End'}, 'blocks': [
            {'type': 'cover', 'title': 'Plan', 'background': 'navy', 'elements': drawing}, {'type': 'contents', 'title': 'Contents'},
            {'type': 'heading', 'text': 'Idea'}, {'type': 'paragraph', 'text': 'A **b**.'}, {'type': 'bullets', 'items': ['x', 'y']},
            {'type': 'numbered', 'items': ['x']}, {'type': 'quote', 'text': 'Q', 'by': 'Me'}, {'type': 'callout', 'title': 'T', 'text': 'C'},
            {'type': 'figures', 'items': [{'value': '6', 'label': 'regions'}]}, {'type': 'table', 'rows': [['A', 'B'], ['x', '1']], 'total_row': True},
            {'type': 'chart', 'chart': chart}, {'type': 'drawing', 'height': 2, 'elements': drawing, 'full_bleed': True},
            {'type': 'columns', 'columns': [{'blocks': [{'type': 'paragraph', 'text': 'L'}]}, [{'type': 'chart', 'chart': chart}]]},
            {'type': 'spacer'}, {'type': 'page_break'}]})
        self.assertEqual(report['parts'], 15)
        self.assertEqual((report['facts']['charts'], report['facts']['drawings']), (2, 1))

    def test_sheets(self):
        data = {'sheet': 'Data', 'options': {'widths': 'A=12', 'freeze': 'A2'},
                'cells': [{'at': 'A1', 'rows': [['Year', '2028'], ['Rail', '180'], ['Sum', '=SUM(B2:B2)']], 'style': {'bold': True, 'fill': 'sand'}}],
                'rules': [{'range': 'B2:B3', 'kind': 'data_bar'}]}
        front = {'sheet': 'Dashboard', 'options': {'position': 0}, 'merges': [{'range': 'A1:C1', 'value': '=Data!B3'}],
                 'charts': [{'at': 'A3', 'chart': {'kind': 'column', 'categories': '=Data!$A$2:$A$3', 'series': [{'name': 's', 'values': '=data!B2:B3'}]}}]}
        report = self.build('xlsx', data, front)
        self.assertEqual(report['drawn'], ['Dashboard', 'Data'])
        self.assertEqual(report['facts']['formulas'], 1)
        with self.assertRaisesRegex(luma_tools.ToolError, "doesn't exist yet"):
            self.build('xlsx', front)

    def test_a_chart_has_a_value_per_category(self):
        with self.assertRaisesRegex(luma_tools.ToolError, '2 values for 1 categories'):
            self.build('pptx', {'action': 'append', 'slides': [{'title': 'x', 'elements': [{'type': 'chart', 'x': 0, 'y': 0, 'w': 2, 'h': 2, 'chart': {
                'kind': 'column', 'categories': ['a'], 'series': [{'name': 's', 'values': [1, 2]}]}}]}]})


if __name__ == '__main__':
    unittest.main()
