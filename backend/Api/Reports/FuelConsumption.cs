using System.Globalization;
using System.Numerics;
using AutoCompass.Transactions;

namespace AutoCompass.Reports;

public sealed record FuelConsumption(string Milliliters, string Kilometers, string? Tenths, string[] Excluded)
{
    public static FuelConsumption Calculate(IEnumerable<HistoryItem> orderedFills, DateOnly start, DateOnly end)
    {
        HistoryItem? opening = null;
        var excluded = new SortedSet<string>(StringComparer.Ordinal);
        var reasons = new HashSet<string>();
        BigInteger volume = 0, distance = 0, pending = 0;
        var comparer = StringComparer.Create(CultureInfo.GetCultureInfo("tr-TR"), true);

        foreach (var fill in orderedFills)
        {
            if (fill.Date > end) break;
            if (opening != null)
            {
                pending += fill.Milliliters;
                if (fill.MissingBefore) reasons.Add("missing");
                if (!comparer.Equals(opening.FuelType?.Trim(), fill.FuelType?.Trim())) reasons.Add("fuel");
                if (fill.Tank == "unknown") reasons.Add("tank");
            }
            if (fill.Tank != "full") continue;
            // Every full fill closes the interval, even when one endpoint has no reading.
            if (fill.Date >= start)
            {
                if (opening != null)
                {
                    var km = fill.Odometer - opening.Odometer;
                    if (km is null) reasons.Add("odometer");
                    else if (km <= 0) reasons.Add("distance");
                    if (km > 0 && reasons.Count == 0)
                    {
                        volume += pending;
                        distance += km.Value;
                    }
                    else excluded.UnionWith(reasons);
                }
                else if (fill.Odometer is null) excluded.Add("odometer");
            }
            opening = fill;
            pending = 0;
            reasons.Clear();
        }

        static string Exact(BigInteger value) => value.ToString(CultureInfo.InvariantCulture);
        string? tenths = null;
        if (distance > 0)
        {
            // mL / km is tenths of a litre per 100 km.
            var quotient = BigInteger.DivRem(volume, distance, out var remainder);
            tenths = Exact(quotient + (remainder * 2 >= distance ? 1 : 0));
        }
        return new(Exact(volume), Exact(distance), tenths, excluded.ToArray());
    }
}
