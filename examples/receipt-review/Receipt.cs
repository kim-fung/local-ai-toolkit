using System.Globalization;
using System.IO;
using System.Text.Json;
using System.Text.RegularExpressions;

namespace ReceiptReview;

internal record Draft(string Merchant, string Date, string Currency, string Subtotal, string Tax, string Total)
{
    public const string Sample = "Harbor Stationery\nDate      2026-12-18\nCurrency         USD\n--------------------\nNotebook       12.00\nInk refill      6.50\n--------------------\nSubtotal       18.50\nTax             1.48\nTotal          19.98";

    public static Draft Parse(string text)
    {
        var lines = text.Split('\n', StringSplitOptions.RemoveEmptyEntries | StringSplitOptions.TrimEntries);
        string Field(string label)
        {
            // The merchant occupies its own line; never reuse it as a labeled field.
            bool Matches(string line) => line.StartsWith(label + " ", StringComparison.OrdinalIgnoreCase);
            var matches = lines.Where(Matches).ToArray();
            return matches.Length == 1 && !Matches(lines[0]) ? matches[0][label.Length..].Trim() : "";
        }
        return new(lines.FirstOrDefault() ?? "", Field("Date"), Field("Currency"),
            Field("Subtotal"), Field("Tax"), Field("Total"));
    }

    private static bool Money(string input, out decimal value)
    {
        value = 0;
        return Regex.IsMatch(input, @"\A[0-9]{1,8}[.,][0-9]{2}\z") &&
            decimal.TryParse(input.Replace(',', '.'), NumberStyles.AllowDecimalPoint, CultureInfo.InvariantCulture, out value);
    }

    public string Validate(out Receipt? result)
    {
        result = null;
        if (!Regex.IsMatch(Merchant, @"\A[\p{L}\p{N}][\p{L}\p{N} .&'’-]{0,59}\z"))
            return "Enter a merchant name starting with a letter or number (60 characters max).";
        if (!DateOnly.TryParseExact(Date, "yyyy-MM-dd", CultureInfo.InvariantCulture, DateTimeStyles.None, out var date))
            return "Use a calendar date in YYYY-MM-DD format.";
        if (Currency is not ("USD" or "CAD" or "EUR" or "GBP")) return "Choose the printed currency.";
        if (!Money(Subtotal, out var subtotal)) return "Check subtotal. Enter an amount like 18.50.";
        if (!Money(Tax, out var tax)) return "Check tax. Enter an amount like 1.48.";
        if (!Money(Total, out var total)) return "Check total. Use digits and two decimal places.";
        if (subtotal + tax != total)
            return FormattableString.Invariant($"Subtotal + tax = {subtotal + tax:F2}. Check all three amounts.");
        result = new(Merchant, date, Currency, subtotal, tax, total);
        return "Amounts balance. Compare all six fields with the receipt.";
    }
}

internal record Receipt(string Merchant, DateOnly Date, string Currency, decimal Subtotal, decimal Tax, decimal Total)
{
    public void Save(string path)
    {
        var bytes = JsonSerializer.SerializeToUtf8Bytes(new { synthetic = true, receipt = this },
            new JsonSerializerOptions { WriteIndented = true });
        using var file = new FileStream(path, FileMode.CreateNew, FileAccess.Write, FileShare.None);
        file.Write(bytes);
    }
}
