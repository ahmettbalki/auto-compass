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
            if (fill.Odometer is null)
            {
                if (opening != null) reasons.Add("odometer");
                if (fill.Date >= start) excluded.Add("odometer");
                continue;
            }
            if (opening != null && fill.Date >= start)
            {
                var km = fill.Odometer.Value - opening.Odometer!.Value;
                if (km <= 0) reasons.Add("distance");
                if (reasons.Count == 0)
                {
                    volume += pending;
                    distance += km;
                }
                else excluded.UnionWith(reasons);
            }
            // A closing fill can open the next interval even when its predecessor was missed.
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
