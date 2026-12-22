/*
MIT License

Copyright (c) 2026 Windows Local AI contributors

Permission is hereby granted, free of charge, to any person obtaining a copy
of this software and associated documentation files (the "Software"), to deal
in the Software without restriction, including without limitation the rights
to use, copy, modify, merge, publish, distribute, sublicense, and/or sell
copies of the Software, and to permit persons to whom the Software is
furnished to do so, subject to the following conditions:

The above copyright notice and this permission notice shall be included in all
copies or substantial portions of the Software.

THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR
IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY,
FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE
AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER
LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM,
OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE
SOFTWARE.
*/

#nullable enable
using System;
using System.Threading;

namespace WinAi.Integration
{
    /// <summary>Ranks an authorized, stable passage snapshot. Call off the UI thread.</summary>
    public static class LocalSearch
    {
        /// <summary>Returns the first best zero-based index, or null for no hit.</summary>
        /// <param name="query">Search text.</param>
        /// <param name="passages">Only passages the current reader may see.</param>
        /// <param name="encode">One approved local encoder, or null for all-term keyword search.</param>
        /// <param name="minimum">Required inclusive cosine threshold for embeddings only.</param>
        /// <param name="cancellation">Checked between calls and before returning an embedding hit.</param>
        public static int? Find(string query, string[] passages, Func<string, double[]>? encode = null,
                                double? minimum = null, CancellationToken cancellation = default)
        {
            cancellation.ThrowIfCancellationRequested();
            if (string.IsNullOrWhiteSpace(query) || passages.Length == 0) return null;
            string[] terms = query.Split((char[]?)null, StringSplitOptions.RemoveEmptyEntries);
            if (encode == null)
            {
                if (minimum.HasValue) throw new ArgumentException("A similarity threshold requires an encoder.");
                for (int i = 0; i < passages.Length; i++)
                {
                    cancellation.ThrowIfCancellationRequested();
                    if (Array.TrueForAll(terms, term => passages[i].Contains(term, StringComparison.OrdinalIgnoreCase))) return i;
                }
                return null;
            }
            if (!minimum.HasValue || !double.IsFinite(minimum.Value) || minimum < -1 || minimum > 1)
                throw new ArgumentOutOfRangeException(nameof(minimum));
            double[] q = Unit(encode(query.Trim()));
            int? best = null;
            double floor = minimum.Value;
            for (int i = 0; i < passages.Length; i++)
            {
                cancellation.ThrowIfCancellationRequested();
                double[] v = Unit(encode(passages[i]));
                if (q.Length != v.Length) throw new ArgumentException("Embedding widths differ.");
                double score = 0;
                for (int j = 0; j < q.Length; j++) score += q[j] * v[j];
                // Keep the first match for ties within rounding error.
                if (best.HasValue ? score > floor + 1e-12 : score >= floor - 1e-12) { floor = score; best = i; }
            }
            cancellation.ThrowIfCancellationRequested();
            return best;
        }

        private static double[] Unit(double[] values)
        {
            double norm = 0;
            foreach (double v in values) norm += v * v;
            if (!(norm > 0) || !double.IsFinite(norm)) throw new ArgumentException("Invalid vector.");
            double scale = Math.Sqrt(norm);
            return Array.ConvertAll(values, v => v / scale);
        }
    }
}
