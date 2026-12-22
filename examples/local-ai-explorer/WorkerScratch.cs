using System;
using System.IO;
using System.Threading.Tasks;

sealed class ScratchCleanupException : IOException
{
    public ScratchCleanupException() : base("Worker scratch cleanup could not be confirmed.") { }
}

static class WorkerScratch
{
    // Only the parent chooses a path. Never delete paths reported by a worker,
    // walk sibling run folders, or follow a linked ancestor during recovery.
    public static async Task<string> WithDirectory(Func<string,Task<string>> run)
    {
        string path = Path.GetFullPath($"../../../.local/run-{Guid.NewGuid():D}",AppContext.BaseDirectory);
        if (ExistsLocally(path)) throw new IOException("Scratch location already exists.");
        try { return await run(path).ConfigureAwait(false); }
        finally
        {
            // Job disposal can precede release of the last native file handle.
            // Cleanup is bounded but independent of the expired request token.
            for (int attempt=0; ; attempt++)
            {
                try
                {
                    if (ExistsLocally(path)) Directory.Delete(path,true);
                    break;
                }
                catch (Exception ex) when (ex is IOException or UnauthorizedAccessException)
                {
                    if (attempt==9) throw new ScratchCleanupException();
                    await Task.Delay(100).ConfigureAwait(false);
                }
            }
        }
    }

    static bool ExistsLocally(string path)
    {
        string at = Path.GetPathRoot(path)!;
        if (new DriveInfo(at).DriveType!=DriveType.Fixed) throw new IOException();
        foreach (string part in path[at.Length..].Split(Path.DirectorySeparatorChar))
        {
            at = Path.Combine(at,part);
            FileAttributes flags;
            try { flags = File.GetAttributes(at); }
            catch (FileNotFoundException) { return false; }
            catch (DirectoryNotFoundException) { return false; }
            if ((flags & (FileAttributes.ReparsePoint | FileAttributes.Offline | FileAttributes.Directory)) != FileAttributes.Directory)
                throw new IOException("Unsafe scratch location.");
        }
        return true;
    }
}
