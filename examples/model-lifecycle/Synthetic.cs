// Offline lifecycle fixture only. Exercise the real catalog and row validator without ORT.
using var store = new Store(args[0]);
if (args[1] == "init") store.Initialize();
else if (args[1] == "revoke") store.Change("revoke", "Z-copy");
else return 2;
var vector = new float[384];
vector[0] = 1;
store.Build(args[2], _ => vector);
return 0;
