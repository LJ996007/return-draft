using System.Collections.Specialized;
using System.Windows.Forms;

namespace ReturnDraft.App;

internal static class Program
{
    private const string Prefix = "（返回稿）";

    private static readonly HashSet<string> SupportedExtensions = new(StringComparer.OrdinalIgnoreCase)
    {
        ".doc",
        ".docx",
        ".docm",
        ".wps"
    };

    [STAThread]
    private static int Main(string[] args)
    {
        if (args.Length != 1 || string.IsNullOrWhiteSpace(args[0]))
        {
            return 10;
        }

        string targetDirectory;
        try
        {
            targetDirectory = Path.GetFullPath(args[0]);
        }
        catch
        {
            return 11;
        }

        if (!Directory.Exists(targetDirectory))
        {
            return 11;
        }

        StringCollection clipboardItems;
        try
        {
            if (!Clipboard.ContainsFileDropList())
            {
                return 20;
            }

            clipboardItems = Clipboard.GetFileDropList();
        }
        catch
        {
            return 21;
        }

        List<CandidateFile> candidates = [];
        foreach (object? rawItem in clipboardItems)
        {
            if (rawItem is not string item)
            {
                continue;
            }

            if (string.IsNullOrWhiteSpace(item))
            {
                continue;
            }

            string extension = Path.GetExtension(item) ?? string.Empty;
            if (!SupportedExtensions.Contains(extension))
            {
                continue;
            }

            candidates.Add(new CandidateFile(
                item,
                Path.GetFileNameWithoutExtension(item),
                extension
            ));
        }

        if (candidates.Count == 0)
        {
            return 20;
        }

        if (candidates.Any(candidate => candidate.BaseName.StartsWith(Prefix, StringComparison.Ordinal)))
        {
            return 22;
        }

        int successCount = 0;
        int failureCount = 0;

        foreach (CandidateFile candidate in candidates)
        {
            try
            {
                string destinationBaseName = Prefix + candidate.BaseName;
                string destinationPath = GetUniqueDestinationPath(targetDirectory, destinationBaseName, candidate.Extension);

                File.Copy(candidate.SourcePath, destinationPath, overwrite: false);
                successCount++;
            }
            catch
            {
                failureCount++;
            }
        }

        if (successCount == 0 && failureCount > 0)
        {
            return 31;
        }

        if (failureCount > 0)
        {
            return 30;
        }

        return 0;
    }

    private static string GetUniqueDestinationPath(string directory, string baseName, string extension)
    {
        string candidatePath = Path.Combine(directory, baseName + extension);
        if (!File.Exists(candidatePath))
        {
            return candidatePath;
        }

        int counter = 2;
        while (true)
        {
            string candidateName = $"{baseName} ({counter}){extension}";
            candidatePath = Path.Combine(directory, candidateName);
            if (!File.Exists(candidatePath))
            {
                return candidatePath;
            }

            counter++;
        }
    }

    private sealed record CandidateFile(
        string SourcePath,
        string BaseName,
        string Extension
    );
}
