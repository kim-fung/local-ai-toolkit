using System;
using System.Linq;

static partial class Caption
{
    static int Main(string[] args)
    {
        if (args.SequenceEqual(new[]{"guards"})) return Run(null, () => {});
        if (!args.SequenceEqual(new[]{"real"})) return 2;
        return Run(generate => {
            int hits = 0;
            foreach (bool clock in new[]{true,false})
            {
                string caption = generate(Image(clock));
                Console.WriteLine($"{(clock ? "clock" : "stop sign")}: {caption}");
                if (Hit(caption,clock)) hits++;
            }
            Console.WriteLine($"Content hits: {hits}/2");
            return hits==2 ? 0 : 1;
        }, () => {});
    }
}
