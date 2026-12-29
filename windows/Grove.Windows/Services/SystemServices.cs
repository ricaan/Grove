using System.Net.NetworkInformation;
using System.Runtime.InteropServices;
using System.Text.Json;
using Grove.Windows.Models;

namespace Grove.Windows.Services;

public static class GrovePaths
{
    public static string AppDataDir
    {
        get
        {
            var dir = Path.Combine(
                Environment.GetFolderPath(Environment.SpecialFolder.LocalApplicationData),
                "Grove"
            );
            Directory.CreateDirectory(dir);
            return dir;
        }
    }

    public static string MetadataPath => Path.Combine(AppDataDir, "metadata.json");
    public static string LogPath => Path.Combine(AppDataDir, "debug.log");

    public static GroveMetadataSidecar LoadMetadata()
    {
        try
        {
            if (!File.Exists(MetadataPath)) return new GroveMetadataSidecar();
            var json = File.ReadAllText(MetadataPath);
            return JsonSerializer.Deserialize<GroveMetadataSidecar>(json) ?? new GroveMetadataSidecar();
        }
        catch
        {
            return new GroveMetadataSidecar();
        }
    }

    public static void SaveMetadata(GroveMetadataSidecar meta)
    {
        try
        {
            var json = JsonSerializer.Serialize(meta, new JsonSerializerOptions { WriteIndented = true });
            var tmp = MetadataPath + ".tmp";
            File.WriteAllText(tmp, json);
            File.Move(tmp, MetadataPath, overwrite: true);
        }
        catch { }
    }
}

public static class GroveLog
{
    private static readonly object Gate = new();

    public static void Write(string message)
    {
        try
        {
            var line = $"[{DateTimeOffset.UtcNow:O}] {message}{Environment.NewLine}";
            lock (Gate)
            {
                File.AppendAllText(GrovePaths.LogPath, line);
            }
        }
        catch { }
    }
}

public static class NetworkInterfaces
{
    public static List<string> ActiveNames()
    {
        var names = new List<string> { "Any" };
        try
        {
            foreach (var ni in NetworkInterface.GetAllNetworkInterfaces())
            {
                if (ni.OperationalStatus == OperationalStatus.Up &&
                    ni.NetworkInterfaceType != NetworkInterfaceType.Loopback)
                {
                    names.Add(ni.Name);
                }
            }
        }
        catch { }
        return names.Distinct().ToList();
    }

    public static bool IsInterfaceUp(string name)
    {
        var trimmed = name.Trim();
        if (string.IsNullOrEmpty(trimmed) || string.Equals(trimmed, "Any", StringComparison.OrdinalIgnoreCase))
            return true;
        return ActiveNames().Contains(trimmed, StringComparer.OrdinalIgnoreCase);
    }
}

public sealed class SleepController
{
    [Flags]
    private enum ExecutionState : uint
    {
        EsAwaymodeRequired = 0x00000040,
        EsContinuous = 0x80000000,
        EsSystemRequired = 0x00000001
    }

    [DllImport("kernel32.dll", SetLastError = true)]
    private static extern ExecutionState SetThreadExecutionState(ExecutionState esFlags);

    private bool _holding;

    public void Update(bool preventSleep)
    {
        if (preventSleep && !_holding)
        {
            SetThreadExecutionState(ExecutionState.EsContinuous | ExecutionState.EsSystemRequired);
            _holding = true;
        }
        else if (!preventSleep && _holding)
        {
            SetThreadExecutionState(ExecutionState.EsContinuous);
            _holding = false;
        }
    }
}
