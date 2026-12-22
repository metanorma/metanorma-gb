# CLAUDE.md

This file provides guidance to Claude Code (claude.ai/code) when working with code in this repository.

## HTML renderer and DOCX engine

GB HTML is rendered by the document HTML engine: `html_engine: :document` → `lib/metanorma/gb/html/renderer.rb` (`Metanorma::Gb::Html::Renderer < Metanorma::Iso::Html::Renderer`, from the metanorma-document HTML renderer). New HTML work goes there or to metanorma-document — never to isodoc.

GB DOCX is `IsoDoc::Gb::Docx` (Uniword, `lib/isodoc/gb/docx/`).

## ABSOLUTE RULE: the legacy isodoc HTML and Word (DOC/MHTML) stacks are FROZEN

The legacy isodoc HTML generation (`lib/isodoc/html_convert.rb`, `lib/isodoc/html_function*`, the `lib/isodoc/function/*` mixins included by `IsoDoc::Common`) and the legacy Word generation (`lib/isodoc/word_convert.rb`, `lib/isodoc/word_function*`, including `IsoDoc::Gb::WordConvert`) are kept ONLY as the reference side of the old-vs-new parity comparison (B5, metanorma/ci#507). They are FROZEN: no feature, no behaviour fix, no spec change. They are deleted under B6 (metanorma/metanorma#1545) after the parity sign-off.

`IsoDoc::Gb::WordConvert` is NOT DOCX. It produces the legacy `.doc` MHTML.

PDF/XSLT (`*.xsl`, PDF converters, PDF specs) is Intelligent2013's lane — do not edit.

New features (e.g. untitled clauses: metanorma/metanorma#1482) are implemented in the new engines only — HTML: the GB HTML renderer / metanorma-document; DOCX: the Uniword adapter; PDF: Intelligent2013.

See metanorma/metanorma#1752 for the scope and the comparisons:
- HTML: old `html_engine: :isodoc` (`IsoDoc::HtmlConvert` / `IsoDoc::Gb::Html...` legacy paths) vs new `html_engine: :document` (`Metanorma::Html`);
- Word: old `doc` (`IsoDoc::Gb::WordConvert`, MHTML) vs new `docx` (`IsoDoc::Gb::Docx`, Uniword).
