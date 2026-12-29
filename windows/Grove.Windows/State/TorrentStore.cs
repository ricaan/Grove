using System.Collections.ObjectModel;
using Grove.Windows.Engine;
using Grove.Windows.Models;
using Grove.Windows.Services;

namespace Grove.Windows.State;

public sealed class TorrentStore : IDisposable
{
    public ObservableCollection<TorrentItem> Torrents { get; } = new();
    public List<TorrentItem> AllTorrents { get; private set; } = new();

    public SidebarFilterKind FilterKind { get; set; } = SidebarFilterKind.All;
    public string? FilterCategory { get; set; }
    public string SearchQuery { get; set; } = string.Empty;
    public TorrentSortOrder SortOrder { get; set; } = TorrentSortOrder.QueueOrder;
    public AppSettings Settings { get; private set; }
    public bool EngineConnected { get; private set; }
    public bool IsFailClosedActive { get; private set; }
    public string EngineStatusText { get; private set; } = "Starting libtorrent…";
    public string? PendingFileSelectionTorrentId { get; set; }

    public long TotalDownloadRate => AllTorrents.Sum(t => t.DownloadRate);
    public long TotalUploadRate => AllTorrents.Sum(t => t.UploadRate);
    public int ActiveCount => AllTorrents.Count(t => t.State is "downloading" or "seeding" or "checking" or "fetchingMetadata");

    private readonly GroveMetadataSidecar _metadata;
    private readonly SleepController _sleep = new();
    private readonly HashSet<string> _pendingMetadataOnly = new(StringComparer.OrdinalIgnoreCase);
    private LibtorrentEngine? _engine;
    private DateTimeOffset _lastSave = DateTimeOffset.UtcNow;
    private bool _vpnPausedByDrop;

    public TorrentStore()
    {
        _metadata = GrovePaths.LoadMetadata();
        Settings = _metadata.Settings;
        StartEngine();
    }

    private void StartEngine()
    {
        try
        {
            GroveLog.Write($"Starting libtorrent engine (stateDir={GrovePaths.AppDataDir}, port={Settings.ListenPort})");
            var eng = new LibtorrentEngine(GrovePaths.AppDataDir);
            eng.Start(Settings.ListenPort);
            GroveLog.Write("libtorrent session created");
            _engine = eng;
            EngineConnected = true;
            var failClosed = ShouldEnforceFailClosed();
            IsFailClosedActive = failClosed;
            EngineStatusText = failClosed
                ? $"Fail-closed: {Settings.BoundInterface} offline"
                : "libtorrent-rasterbar live";
            eng.ApplySettings(Settings, failClosed);
            GroveLog.Write($"Engine started. failClosed={failClosed} iface={Settings.BoundInterface}");
        }
        catch (Exception ex)
        {
            EngineConnected = false;
            EngineStatusText = $"Engine error: {ex.Message}";
            GroveLog.Write($"Engine start failed: {ex}");
        }
    }

    public bool ShouldEnforceFailClosed()
    {
        if (!Settings.PauseOnInterfaceDrop) return false;
        var iface = Settings.BoundInterface.Trim();
        if (string.IsNullOrEmpty(iface) || string.Equals(iface, "Any", StringComparison.OrdinalIgnoreCase))
            return false;
        return !NetworkInterfaces.IsInterfaceUp(iface);
    }

    public void Tick()
    {
        if (_engine is null) return;

        // Fail-closed VPN / bound interface check
        if (Settings.PauseOnInterfaceDrop &&
            !string.IsNullOrWhiteSpace(Settings.BoundInterface) &&
            !string.Equals(Settings.BoundInterface, "Any", StringComparison.OrdinalIgnoreCase))
        {
            var isUp = NetworkInterfaces.IsInterfaceUp(Settings.BoundInterface);
            if (!isUp && !_vpnPausedByDrop)
            {
                _vpnPausedByDrop = true;
                IsFailClosedActive = true;
                EngineStatusText = $"Fail-closed: {Settings.BoundInterface} offline";
                _engine.SetFailClosed(true, Settings.BoundInterface, Settings.ListenPort);
                GroveLog.Write($"VPN dropped: {Settings.BoundInterface} — fail-closed active");
            }
            else if (isUp && _vpnPausedByDrop)
            {
                _vpnPausedByDrop = false;
                IsFailClosedActive = false;
                EngineStatusText = "libtorrent-rasterbar live";
                _engine.ApplySettings(Settings, false);
                GroveLog.Write($"VPN restored: {Settings.BoundInterface}");
            }
        }

        var payload = _engine.PollSnapshot();
        if (payload is not null)
        {
            foreach (var t in payload.Torrents)
            {
                if (_metadata.TorrentCategories.TryGetValue(t.Id, out var cat))
                    t.Category = cat;
            }
            AllTorrents = payload.Torrents;
            RefreshFiltered();

            if (PendingFileSelectionTorrentId is null)
            {
                var ready = AllTorrents.FirstOrDefault(t => _pendingMetadataOnly.Contains(t.Id) && t.Files.Count > 0);
                if (ready is not null)
                    PendingFileSelectionTorrentId = ready.Id;
            }
        }

        _sleep.Update(Settings.PreventSleepWhileActive && AllTorrents.Any(t => t.State is "downloading" or "seeding"));

        if ((DateTimeOffset.UtcNow - _lastSave).TotalSeconds > 20)
        {
            _lastSave = DateTimeOffset.UtcNow;
            _engine.SaveStateAndResumeData();
        }
    }

    public int CountFor(SidebarFilterKind kind) => kind switch
    {
        SidebarFilterKind.All => AllTorrents.Count,
        SidebarFilterKind.Downloading => AllTorrents.Count(t => t.State is "downloading" or "fetchingMetadata"),
        SidebarFilterKind.Seeding => AllTorrents.Count(t => t.State == "seeding"),
        SidebarFilterKind.Completed => AllTorrents.Count(t => t.State == "completed" || t.Progress >= 1.0),
        SidebarFilterKind.Paused => AllTorrents.Count(t => t.State == "paused"),
        _ => 0
    };

    public void RefreshFiltered()
    {
        IEnumerable<TorrentItem> q = AllTorrents;
        q = FilterKind switch
        {
            SidebarFilterKind.Downloading => q.Where(t => t.State is "downloading" or "fetchingMetadata"),
            SidebarFilterKind.Seeding => q.Where(t => t.State == "seeding"),
            SidebarFilterKind.Completed => q.Where(t => t.State == "completed" || t.Progress >= 1.0),
            SidebarFilterKind.Paused => q.Where(t => t.State == "paused"),
            SidebarFilterKind.Category when !string.IsNullOrEmpty(FilterCategory) => q.Where(t => t.Category == FilterCategory),
            _ => q
        };

        if (!string.IsNullOrWhiteSpace(SearchQuery))
        {
            var term = SearchQuery.Trim();
            q = q.Where(t => t.Name.Contains(term, StringComparison.OrdinalIgnoreCase)
                             || (t.Category?.Contains(term, StringComparison.OrdinalIgnoreCase) ?? false));
        }

        q = SortOrder switch
        {
            TorrentSortOrder.Name => q.OrderBy(t => t.Name, StringComparer.OrdinalIgnoreCase),
            TorrentSortOrder.Progress => q.OrderByDescending(t => t.Progress),
            TorrentSortOrder.DownloadSpeed => q.OrderByDescending(t => t.DownloadRate),
            TorrentSortOrder.UploadSpeed => q.OrderByDescending(t => t.UploadRate),
            TorrentSortOrder.Size => q.OrderByDescending(t => t.TotalSize),
            TorrentSortOrder.Ratio => q.OrderByDescending(t => t.Ratio),
            _ => q.OrderBy(t => t.QueuePosition)
        };

        var result = q.ToList();
        Torrents.Clear();
        foreach (var item in result)
            Torrents.Add(item);
    }

    public void SaveSettings()
    {
        _metadata.Settings = Settings;
        GrovePaths.SaveMetadata(_metadata);
        var fc = ShouldEnforceFailClosed();
        IsFailClosedActive = fc;
        EngineStatusText = fc
            ? $"Fail-closed: {Settings.BoundInterface} offline"
            : (EngineConnected ? "libtorrent-rasterbar live" : EngineStatusText);
        _engine?.ApplySettings(Settings, fc);
    }

    public async Task AddTorrentAsync(string source, string savePath, string? category, bool sequential, bool startPaused, bool metadataOnly, int[]? filePriorities = null)
    {
        if (_engine is null) throw new InvalidOperationException("Engine is not initialized.");
        var trimmed = source.Trim();
        string hash;

        if (trimmed.StartsWith("magnet:", StringComparison.OrdinalIgnoreCase))
        {
            hash = await Task.Run(() => _engine.AddMagnet(trimmed, savePath, sequential, startPaused, metadataOnly));
            if (AllTorrents.Any(t => string.Equals(t.Id, hash, StringComparison.OrdinalIgnoreCase)))
                throw new InvalidOperationException("This torrent is already in your list.");
            if (metadataOnly) _pendingMetadataOnly.Add(hash);
            AllTorrents.Insert(0, new TorrentItem
            {
                Id = hash,
                Name = ExtractMagnetName(trimmed) ?? hash,
                State = "fetchingMetadata",
                SavePath = savePath,
                Category = category,
                Sequential = sequential
            });
            RefreshFiltered();
        }
        else if (trimmed.StartsWith("http://", StringComparison.OrdinalIgnoreCase) ||
                 trimmed.StartsWith("https://", StringComparison.OrdinalIgnoreCase))
        {
            using var http = new HttpClient();
            var bytes = await http.GetByteArrayAsync(trimmed);
            var temp = Path.Combine(GrovePaths.AppDataDir, $"{Guid.NewGuid()}.torrent");
            await File.WriteAllBytesAsync(temp, bytes);
            try
            {
                hash = await Task.Run(() => _engine.AddTorrentFile(temp, savePath, filePriorities ?? Array.Empty<int>(), sequential, startPaused));
            }
            finally
            {
                if (File.Exists(temp)) File.Delete(temp);
            }
        }
        else
        {
            hash = await Task.Run(() => _engine.AddTorrentFile(trimmed, savePath, filePriorities ?? Array.Empty<int>(), sequential, startPaused));
        }

        if (!string.IsNullOrWhiteSpace(category))
        {
            _metadata.TorrentCategories[hash] = category;
            GrovePaths.SaveMetadata(_metadata);
        }
    }

    public void ConfirmMagnetFiles(string id, int[] priorities)
    {
        _pendingMetadataOnly.Remove(id);
        PendingFileSelectionTorrentId = null;
        _engine?.StartWithPriorities(id, priorities);
    }

    public void Pause(string id) => _engine?.Pause(id);
    public void Resume(string id) => _engine?.Resume(id);
    public void Recheck(string id) => _engine?.Recheck(id);
    public void Remove(string id, bool deleteFiles)
    {
        _engine?.Remove(id, deleteFiles);
        _metadata.TorrentCategories.Remove(id);
        GrovePaths.SaveMetadata(_metadata);
        AllTorrents.RemoveAll(t => t.Id == id);
        RefreshFiltered();
    }
    public void SetSequential(string id, bool enabled) => _engine?.SetSequential(id, enabled);
    public void SetFilePriority(string id, int fileIndex, int priority) => _engine?.SetFilePriority(id, fileIndex, priority);
    public void PauseAll() => _engine?.PauseAll();
    public void ResumeAll() => _engine?.ResumeAll();

    private static string? ExtractMagnetName(string uri)
    {
        var q = uri.IndexOf('?');
        if (q < 0) return null;
        foreach (var part in uri[(q + 1)..].Split('&'))
        {
            if (part.StartsWith("dn=", StringComparison.OrdinalIgnoreCase))
                return Uri.UnescapeDataString(part[3..].Replace('+', ' '));
        }
        return null;
    }

    public void Dispose()
    {
        _sleep.Update(false);
        GrovePaths.SaveMetadata(_metadata);
        _engine?.Dispose();
        _engine = null;
    }
}
