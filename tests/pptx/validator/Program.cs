// Validates PPTX files against the Office 2021 schemas of the Open XML SDK,
// with no baseline of accepted errors.
//
// Adapted from tools/openxml-validator of moonbitlang/office.mbt
// (Apache-2.0), which validates the decks of its own tests the same way.

using DocumentFormat.OpenXml;
using DocumentFormat.OpenXml.Packaging;
using DocumentFormat.OpenXml.Validation;

if (args.Length == 0)
{
    Console.Error.WriteLine("usage: PptxValidator <deck.pptx>...");
    return 2;
}

var failed = 0;
foreach (var path in args)
{
    try
    {
        using var deck = PresentationDocument.Open(path, false);
        var errors = new OpenXmlValidator(FileFormatVersions.Office2021)
            .Validate(deck)
            .OrderBy(e => $"{e.Path?.PartUri}\n{e.Path?.XPath}\n{e.Id}")
            .ToList();
        foreach (var e in errors)
        {
            Console.Error.WriteLine($"{path}: {e.Path?.PartUri} {e.Path?.XPath} {e.Id} {e.Description}");
        }
        if (errors.Count > 0)
        {
            failed++;
        }
        Console.WriteLine($"{path}: {errors.Count} error(s)");
    }
    catch (Exception ex)
    {
        failed++;
        Console.Error.WriteLine($"{path}: cannot open: {ex.GetType().Name}: {ex.Message}");
    }
}
return failed == 0 ? 0 : 1;
