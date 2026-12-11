import json
import os
import unittest
from pathlib import Path
from tempfile import TemporaryDirectory
from unittest.mock import patch

from federal_register import build, document

ROW = {"document_number": "2026-00001", "title": "Sample rule", "type": "Rule",
       "publication_date": "2026-12-10", "abstract": None,
       "html_url": "https://www.federalregister.gov/documents/2026/12/10/2026-00001/sample",
       "pdf_url": "https://www.govinfo.gov/content/pkg/FR-2026-12-10/pdf/2026-00001.pdf",
       "agencies": [{"name": "Sample Agency", "id": 1}, {"raw_name": "NO NAME"}],
       "excerpts": "not kept"}


class FederalRegisterTests(unittest.TestCase):
    def test_keeps_only_what_the_app_reads(self):
        row = document(ROW)
        self.assertEqual(row["agencies"], [{"name": "Sample Agency"}])
        self.assertNotIn("excerpts", row)

    def test_drops_rows_without_a_federal_register_link(self):
        self.assertIsNone(document(dict(ROW, html_url="https://example.com/x")))
        self.assertIsNone(document(dict(ROW, title="")))

    def test_writes_the_snapshot(self):
        start = os.getcwd()
        with TemporaryDirectory() as folder, \
                patch("federal_register.fetch", return_value={"results": [ROW]}):
            os.chdir(folder)
            try:
                build()
                data = json.loads(Path("federal-register.json").read_text())
                self.assertEqual(data["results"][0]["document_number"], "2026-00001")
                self.assertTrue(data["captured"].endswith("Z"))
            finally:
                os.chdir(start)


if __name__ == "__main__":
    unittest.main()
