using System.Text.Json.Serialization;

namespace Grove.Windows.Models;

public enum SidebarFilterKind
{
    All,
    Downloading,
    Seeding,
    Completed,
    Paused,
    Category
}

public enum TorrentSortOrder
{
    QueueOrder,
    Name,
    Progress,
    DownloadSpeed,
    UploadSpeed,
    Size,
    Ratio
}

public enum EncryptionMode
{
    Enabled = 0,
    Forced = 1,
    Disabled = 2
}

public enum ProxyKind
{
    None = 0,
    Socks5 = 1,
    Socks5Auth = 2,
    Http = 3,
    HttpAuth = 4
}

public sealed class TorrentFileEntry
{
    [JsonPropertyName("id")] public int Id { get; set; }
    [JsonPropertyName("path")] public string Path { get; set; } = string.Empty;
    [JsonPropertyName("size")] public long Size { get; set; }
    [JsonPropertyName("downloaded")] public long Downloaded { get; set; }
    [JsonPropertyName("priority")] public int Priority { get; set; } = 4;

    public string FileName => System.IO.Path.GetFileName(Path);
    public double Progress => Size > 0 ? Math.Min(1.0, (double)Downloaded / Size) : 0.0;
}

public sealed class TrackerEntry
{
    [JsonPropertyName("id")] public string Id { get; set; } = string.Empty;
    [JsonPropertyName("url")] public string Url { get; set; } = string.Empty;
    [JsonPropertyName("tier")] public int Tier { get; set; }
    [JsonPropertyName("status")] public string Status { get; set; } = string.Empty;
    [JsonPropertyName("seeds")] public int Seeds { get; set; }
    [JsonPropertyName("leechers")] public int Leechers { get; set; }
    [JsonPropertyName("message")] public string Message { get; set; } = string.Empty;
}

public sealed class PeerEntry
{
    [JsonPropertyName("id")] public string Id { get; set; } = string.Empty;
    [JsonPropertyName("address")] public string Address { get; set; } = string.Empty;
    [JsonPropertyName("client")] public string Client { get; set; } = string.Empty;
    [JsonPropertyName("downloadRate")] public long DownloadRate { get; set; }
    [JsonPropertyName("uploadRate")] public long UploadRate { get; set; }
    [JsonPropertyName("progress")] public double Progress { get; set; }
}

public sealed class BridgeEventDto
{
    [JsonPropertyName("title")] public string Title { get; set; } = string.Empty;
    [JsonPropertyName("detail")] public string Detail { get; set; } = string.Empty;
    [JsonPropertyName("important")] public bool Important { get; set; }
}

public sealed class TorrentItem
{
    [JsonPropertyName("id")] public string Id { get; set; } = string.Empty;
    [JsonPropertyName("name")] public string Name { get; set; } = string.Empty;
    [JsonPropertyName("state")] public string State { get; set; } = "paused";
    [JsonPropertyName("progress")] public double Progress { get; set; }
    [JsonPropertyName("totalSize")] public long TotalSize { get; set; }
    [JsonPropertyName("downloadedBytes")] public long DownloadedBytes { get; set; }
    [JsonPropertyName("uploadedBytes")] public long UploadedBytes { get; set; }
    [JsonPropertyName("downloadRate")] public long DownloadRate { get; set; }
    [JsonPropertyName("uploadRate")] public long UploadRate { get; set; }
    [JsonPropertyName("seedsConnected")] public int SeedsConnected { get; set; }
    [JsonPropertyName("seedsTotal")] public int SeedsTotal { get; set; }
    [JsonPropertyName("peersConnected")] public int PeersConnected { get; set; }
    [JsonPropertyName("peersTotal")] public int PeersTotal { get; set; }
    [JsonPropertyName("etaSeconds")] public long EtaSeconds { get; set; } = -1;
    [JsonPropertyName("ratio")] public double Ratio { get; set; }
    [JsonPropertyName("queuePosition")] public int QueuePosition { get; set; }
    [JsonPropertyName("savePath")] public string SavePath { get; set; } = string.Empty;
    [JsonPropertyName("sequential")] public bool Sequential { get; set; }
    [JsonPropertyName("downloadLimitKBps")] public int DownloadLimitKBps { get; set; }
    [JsonPropertyName("uploadLimitKBps")] public int UploadLimitKBps { get; set; }
    [JsonPropertyName("errorMessage")] public string ErrorMessage { get; set; } = string.Empty;
    [JsonPropertyName("pieceCount")] public int PieceCount { get; set; }
    [JsonPropertyName("pieces")] public List<int> Pieces { get; set; } = new();
    [JsonPropertyName("files")] public List<TorrentFileEntry> Files { get; set; } = new();
    [JsonPropertyName("trackers")] public List<TrackerEntry> Trackers { get; set; } = new();
    [JsonPropertyName("peers")] public List<PeerEntry> Peers { get; set; } = new();

    public string? Category { get; set; }
    public bool NeedsFileSelection => Files.Count > 0 && Files.All(f => f.Priority == 0);

    public string StateLabel => State switch
    {
        "downloading" => "Downloading",
        "seeding" => "Seeding",
        "completed" => "Completed",
        "checking" => "Checking",
        "fetchingMetadata" => "Fetching metadata",
        "error" => "Error",
        _ => "Paused"
    };
}

public sealed class BridgePollPayload
{
    [JsonPropertyName("torrents")] public List<TorrentItem> Torrents { get; set; } = new();
    [JsonPropertyName("events")] public List<BridgeEventDto> Events { get; set; } = new();
}

public sealed class BridgeInspectPayload
{
    [JsonPropertyName("name")] public string Name { get; set; } = string.Empty;
    [JsonPropertyName("totalSize")] public long TotalSize { get; set; }
    [JsonPropertyName("pieceCount")] public int PieceCount { get; set; }
    [JsonPropertyName("files")] public List<TorrentFileEntry> Files { get; set; } = new();
}

public sealed class AppSettings
{
    public string DefaultSavePath { get; set; } = Path.Combine(
        Environment.GetFolderPath(Environment.SpecialFolder.UserProfile),
        "Downloads"
    );
    public int ListenPort { get; set; } = 51413;
    public bool EnableDHT { get; set; } = true;
    public bool EnablePEX { get; set; } = true;
    public bool EnableLPD { get; set; } = true;
    public bool EnableUPnP { get; set; } = true;
    public EncryptionMode EncryptionMode { get; set; } = EncryptionMode.Enabled;
    public int GlobalDownloadLimitKBps { get; set; }
    public int GlobalUploadLimitKBps { get; set; }
    public int AltDownloadLimitKBps { get; set; } = 2048;
    public int AltUploadLimitKBps { get; set; } = 512;
    public bool UseAltSpeedLimits { get; set; }
    public int MaxActiveDownloads { get; set; } = 4;
    public int MaxActiveSeeds { get; set; } = 4;
    public int MaxActiveTorrents { get; set; } = 8;
    public ProxyKind ProxyKind { get; set; } = ProxyKind.None;
    public string ProxyHost { get; set; } = string.Empty;
    public int ProxyPort { get; set; } = 1080;
    public string ProxyUsername { get; set; } = string.Empty;
    public string ProxyPassword { get; set; } = string.Empty;
    public string BoundInterface { get; set; } = "Any";
    public bool PauseOnInterfaceDrop { get; set; } = true;
    public bool PreventSleepWhileActive { get; set; } = true;
    public bool ClearGlass { get; set; } = true;
    public bool FocusMode { get; set; }
}

public sealed class GroveMetadataSidecar
{
    public AppSettings Settings { get; set; } = new();
    public Dictionary<string, string> TorrentCategories { get; set; } = new();
}

public static class Formatters
{
    private static readonly string[] Units = { "B", "KB", "MB", "GB", "TB" };

    public static string Bytes(long count)
    {
        double size = Math.Max(0, count);
        int unit = 0;
        while (size >= 1024 && unit < Units.Length - 1)
        {
            size /= 1024;
            unit++;
        }
        return unit == 0 ? $"{size:0} B" : $"{size:0.0} {Units[unit]}";
    }

    public static string Speed(long bytesPerSec)
    {
        if (bytesPerSec <= 0) return "0 KB/s";
        return $"{Bytes(bytesPerSec)}/s";
    }

    public static string Percent(double progress)
    {
        var pct = Math.Clamp(progress, 0, 1) * 100.0;
        return pct >= 100 ? "100%" : $"{pct:0.0}%";
    }

    public static string Eta(long seconds)
    {
        if (seconds <= 0 || seconds >= 864_000) return "—";
        var h = seconds / 3600;
        var m = (seconds % 3600) / 60;
        var s = seconds % 60;
        if (h > 0) return $"{h}h {m}m";
        if (m > 0) return $"{m}m {s}s";
        return $"{s}s";
    }
}
