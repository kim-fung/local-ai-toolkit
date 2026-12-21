using System;

// Only the launcher's disposable directory contains the two files and scratch lease.
if (args.Length != 1) return 2;
try
{
    using var store = new Store(AppContext.BaseDirectory);
    store.Read(args[0], 384);
    Console.WriteLine("validated");
    return 0;
}
catch (Exception)
{
    return 2;
}
