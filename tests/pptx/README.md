# PPTX probes

One Typst document per feature area of the PPTX export. CI exports each with
the CLI and validates the deck against the Office 2021 schemas of the Open
XML SDK, with no baseline of accepted errors
(`scripts/ci/pptx_validate.sh`, which needs .NET 8). `validator/` is that
validator. The `pptx` stage of `tests/runner` checks the export's content on
the whole paged corpus; these probes check the package against the schema.
