using System.Runtime.InteropServices;
using System.Text;
using System.Text.Json;
using Grove.Windows.Models;
using Grove.Windows.Services;

namespace Grove.Windows.Engine;

[StructLayout(LayoutKind.Sequential)]
internal struct GroveEngineSettingsNative
{
    public int ListenPort;
    [MarshalAs(UnmanagedType.I1)] public bool EnableDht;
    [MarshalAs(UnmanagedType.I1)] public bool EnablePex;
    [MarshalAs(UnmanagedType.I1)] public bool EnableLpd;
    [MarshalAs(UnmanagedType.I1)] public bool EnableUpnp;
    public int EncryptionMode;
    public int DownloadLimitKBps;
    public int UploadLimitKBps;
    public int MaxActiveDownloads;
    public int MaxActiveSeeds;
    public int MaxActiveTorrents;
    public int ProxyType;
    public IntPtr ProxyHost;
    public int ProxyPort;
    public IntPtr ProxyUsername;
    public IntPtr ProxyPassword;
    public IntPtr BoundInterface;
    [MarshalAs(UnmanagedType.I1)] public bool FailClosed;
}

internal static class GroveBridgeNative
{
    private const string DllName = "GroveBridge.dll";

    [DllImport(DllName, CallingConvention = CallingConvention.Cdecl)]
    public static extern IntPtr grove_session_create(
        [MarshalAs(UnmanagedType.LPUTF8Str)] string stateDir,
        int listenPort,
        byte[] errBuf,
        nuint errLen
    );

    [DllImport(DllName, CallingConvention = CallingConvention.Cdecl)]
    public static extern void grove_session_destroy(IntPtr session);

    [DllImport(DllName, CallingConvention = CallingConvention.Cdecl)]
    public static extern void grove_session_request_resume_data(IntPtr session);

    [DllImport(DllName, CallingConvention = CallingConvention.Cdecl)]
    public static extern void grove_session_save_state(
        IntPtr session,
        [MarshalAs(UnmanagedType.LPUTF8Str)] string stateDir
    );

    [DllImport(DllName, CallingConvention = CallingConvention.Cdecl)]
    [return: MarshalAs(UnmanagedType.I1)]
    public static extern bool grove_session_apply_settings(
        IntPtr session,
        ref GroveEngineSettingsNative settings,
        byte[] errBuf,
        nuint errLen
    );

    [DllImport(DllName, CallingConvention = CallingConvention.Cdecl)]
    [return: MarshalAs(UnmanagedType.I1)]
    public static extern bool grove_session_add_magnet(
        IntPtr session,
        [MarshalAs(UnmanagedType.LPUTF8Str)] string magnetUri,
        [MarshalAs(UnmanagedType.LPUTF8Str)] string savePath,
        [MarshalAs(UnmanagedType.I1)] bool sequential,
        [MarshalAs(UnmanagedType.I1)] bool startPaused,
        [MarshalAs(UnmanagedType.I1)] bool metadataOnly,
        byte[] outHash,
        nuint outHashLen,
        byte[] errBuf,
        nuint errLen
    );

    [DllImport(DllName, CallingConvention = CallingConvention.Cdecl)]
    [return: MarshalAs(UnmanagedType.I1)]
    public static extern bool grove_session_add_torrent_file(
        IntPtr session,
        [MarshalAs(UnmanagedType.LPUTF8Str)] string torrentPath,
        [MarshalAs(UnmanagedType.LPUTF8Str)] string savePath,
        int[]? filePriorities,
        nuint fileCount,
        [MarshalAs(UnmanagedType.I1)] bool sequential,
        [MarshalAs(UnmanagedType.I1)] bool startPaused,
        byte[] outHash,
        nuint outHashLen,
        byte[] errBuf,
        nuint errLen
    );

    [DllImport(DllName, CallingConvention = CallingConvention.Cdecl)]
    [return: MarshalAs(UnmanagedType.I1)]
    public static extern bool grove_inspect_torrent_file(
        [MarshalAs(UnmanagedType.LPUTF8Str)] string torrentPath,
        out IntPtr outJson,
        byte[] errBuf,
        nuint errLen
    );

    [DllImport(DllName, CallingConvention = CallingConvention.Cdecl)]
    [return: MarshalAs(UnmanagedType.I1)]
    public static extern bool grove_create_torrent(
        [MarshalAs(UnmanagedType.LPUTF8Str)] string sourcePath,
        [MarshalAs(UnmanagedType.LPUTF8Str)] string outputPath,
        [MarshalAs(UnmanagedType.LPUTF8Str)] string trackersCsv,
        [MarshalAs(UnmanagedType.LPUTF8Str)] string comment,
        [MarshalAs(UnmanagedType.I1)] bool isPrivate,
        int pieceSizeBytes,
        byte[] errBuf,
        nuint errLen
    );

    [DllImport(DllName, CallingConvention = CallingConvention.Cdecl)]
    [return: MarshalAs(UnmanagedType.I1)]
    public static extern bool grove_session_poll_json(IntPtr session, out IntPtr outJson);

    [DllImport(DllName, CallingConvention = CallingConvention.Cdecl)]
    public static extern void grove_free_string(IntPtr ptr);

    [DllImport(DllName, CallingConvention = CallingConvention.Cdecl)]
    [return: MarshalAs(UnmanagedType.I1)]
    public static extern bool grove_torrent_pause(IntPtr session, [MarshalAs(UnmanagedType.LPUTF8Str)] string hash);

    [DllImport(DllName, CallingConvention = CallingConvention.Cdecl)]
    [return: MarshalAs(UnmanagedType.I1)]
    public static extern bool grove_torrent_resume(IntPtr session, [MarshalAs(UnmanagedType.LPUTF8Str)] string hash);

    [DllImport(DllName, CallingConvention = CallingConvention.Cdecl)]
    [return: MarshalAs(UnmanagedType.I1)]
    public static extern bool grove_torrent_recheck(IntPtr session, [MarshalAs(UnmanagedType.LPUTF8Str)] string hash);

    [DllImport(DllName, CallingConvention = CallingConvention.Cdecl)]
    [return: MarshalAs(UnmanagedType.I1)]
    public static extern bool grove_torrent_remove(IntPtr session, [MarshalAs(UnmanagedType.LPUTF8Str)] string hash, [MarshalAs(UnmanagedType.I1)] bool deleteFiles);

    [DllImport(DllName, CallingConvention = CallingConvention.Cdecl)]
    [return: MarshalAs(UnmanagedType.I1)]
    public static extern bool grove_torrent_set_sequential(IntPtr session, [MarshalAs(UnmanagedType.LPUTF8Str)] string hash, [MarshalAs(UnmanagedType.I1)] bool enabled);

    [DllImport(DllName, CallingConvention = CallingConvention.Cdecl)]
    [return: MarshalAs(UnmanagedType.I1)]
    public static extern bool grove_torrent_set_file_priority(IntPtr session, [MarshalAs(UnmanagedType.LPUTF8Str)] string hash, int fileIndex, int priority);

    [DllImport(DllName, CallingConvention = CallingConvention.Cdecl)]
    [return: MarshalAs(UnmanagedType.I1)]
    public static extern bool grove_torrent_start_with_priorities(IntPtr session, [MarshalAs(UnmanagedType.LPUTF8Str)] string hash, int[] filePriorities, nuint fileCount);

    [DllImport(DllName, CallingConvention = CallingConvention.Cdecl)]
    [return: MarshalAs(UnmanagedType.I1)]
    public static extern bool grove_session_set_fail_closed(IntPtr session, [MarshalAs(UnmanagedType.I1)] bool active, [MarshalAs(UnmanagedType.LPUTF8Str)] string boundInterface, int listenPort);

    [DllImport(DllName, CallingConvention = CallingConvention.Cdecl)]
    [return: MarshalAs(UnmanagedType.I1)]
    public static extern bool grove_session_pause_all(IntPtr session);

    [DllImport(DllName, CallingConvention = CallingConvention.Cdecl)]
    [return: MarshalAs(UnmanagedType.I1)]
    public static extern bool grove_session_resume_all(IntPtr session);
}

public sealed class LibtorrentEngine : IDisposable
{
    private IntPtr _session = IntPtr.Zero;
    private readonly string _stateDir;
    private readonly object _gate = new();

    public LibtorrentEngine(string stateDir)
    {
        _stateDir = stateDir;
    }

    public void Start(int listenPort)
    {
        lock (_gate)
        {
            var err = new byte[512];
            var ptr = GroveBridgeNative.grove_session_create(_stateDir, listenPort, err, (nuint)err.Length);
            if (ptr == IntPtr.Zero)
            {
                throw new InvalidOperationException(DecodeCString(err) is { Length: > 0 } msg
                    ? msg
                    : "Failed to initialize libtorrent session");
            }
            _session = ptr;
        }
    }

    public void ApplySettings(AppSettings s, bool failClosed)
    {
        lock (_gate)
        {
            if (_session == IntPtr.Zero) return;
            var hostPtr = Marshal.StringToCoTaskMemUTF8(s.ProxyHost);
            var userPtr = Marshal.StringToCoTaskMemUTF8(s.ProxyUsername);
            var passPtr = Marshal.StringToCoTaskMemUTF8(s.ProxyPassword);
            var ifacePtr = Marshal.StringToCoTaskMemUTF8(s.BoundInterface);
            try
            {
                var native = new GroveEngineSettingsNative
                {
                    ListenPort = s.ListenPort,
                    EnableDht = s.EnableDHT,
                    EnablePex = s.EnablePEX,
                    EnableLpd = s.EnableLPD,
                    EnableUpnp = s.EnableUPnP,
                    EncryptionMode = (int)s.EncryptionMode,
                    DownloadLimitKBps = s.UseAltSpeedLimits ? s.AltDownloadLimitKBps : s.GlobalDownloadLimitKBps,
                    UploadLimitKBps = s.UseAltSpeedLimits ? s.AltUploadLimitKBps : s.GlobalUploadLimitKBps,
                    MaxActiveDownloads = s.MaxActiveDownloads,
                    MaxActiveSeeds = s.MaxActiveSeeds,
                    MaxActiveTorrents = s.MaxActiveTorrents,
                    ProxyType = (int)s.ProxyKind,
                    ProxyHost = hostPtr,
                    ProxyPort = s.ProxyPort,
                    ProxyUsername = userPtr,
                    ProxyPassword = passPtr,
                    BoundInterface = ifacePtr,
                    FailClosed = failClosed
                };
                var err = new byte[256];
                GroveBridgeNative.grove_session_apply_settings(_session, ref native, err, (nuint)err.Length);
            }
            finally
            {
                Marshal.FreeCoTaskMem(hostPtr);
                Marshal.FreeCoTaskMem(userPtr);
                Marshal.FreeCoTaskMem(passPtr);
                Marshal.FreeCoTaskMem(ifacePtr);
            }
        }
    }

    public void SetFailClosed(bool active, string boundInterface, int listenPort)
    {
        lock (_gate)
        {
            if (_session == IntPtr.Zero) return;
            GroveBridgeNative.grove_session_set_fail_closed(_session, active, boundInterface, listenPort);
        }
    }

    public BridgePollPayload? PollSnapshot()
    {
        lock (_gate)
        {
            if (_session == IntPtr.Zero) return null;
            if (!GroveBridgeNative.grove_session_poll_json(_session, out var ptr) || ptr == IntPtr.Zero)
                return null;
            try
            {
                var json = Marshal.PtrToStringUTF8(ptr);
                if (string.IsNullOrEmpty(json)) return null;
                return JsonSerializer.Deserialize<BridgePollPayload>(json);
            }
            catch (Exception ex)
            {
                GroveLog.Write($"PollSnapshot decode error: {ex.Message}");
                return null;
            }
            finally
            {
                GroveBridgeNative.grove_free_string(ptr);
            }
        }
    }

    public string AddMagnet(string uri, string savePath, bool sequential, bool startPaused, bool metadataOnly)
    {
        lock (_gate)
        {
            if (_session == IntPtr.Zero) throw new InvalidOperationException("Engine is not running.");
            var hash = new byte[128];
            var err = new byte[512];
            var ok = GroveBridgeNative.grove_session_add_magnet(
                _session, uri, savePath, sequential, startPaused, metadataOnly,
                hash, (nuint)hash.Length, err, (nuint)err.Length);
            if (!ok) throw new InvalidOperationException(DecodeCString(err));
            return DecodeCString(hash);
        }
    }

    public string AddTorrentFile(string path, string savePath, int[] priorities, bool sequential, bool startPaused)
    {
        lock (_gate)
        {
            if (_session == IntPtr.Zero) throw new InvalidOperationException("Engine is not running.");
            var hash = new byte[128];
            var err = new byte[512];
            var ok = GroveBridgeNative.grove_session_add_torrent_file(
                _session, path, savePath,
                priorities.Length > 0 ? priorities : null, (nuint)priorities.Length,
                sequential, startPaused,
                hash, (nuint)hash.Length, err, (nuint)err.Length);
            if (!ok) throw new InvalidOperationException(DecodeCString(err));
            return DecodeCString(hash);
        }
    }

    public static BridgeInspectPayload InspectTorrentFile(string path)
    {
        var err = new byte[512];
        if (!GroveBridgeNative.grove_inspect_torrent_file(path, out var ptr, err, (nuint)err.Length) || ptr == IntPtr.Zero)
            throw new InvalidOperationException(DecodeCString(err));
        try
        {
            var json = Marshal.PtrToStringUTF8(ptr) ?? throw new InvalidOperationException("Empty inspect response");
            return JsonSerializer.Deserialize<BridgeInspectPayload>(json) ?? throw new InvalidOperationException("Invalid inspect JSON");
        }
        finally
        {
            GroveBridgeNative.grove_free_string(ptr);
        }
    }

    public static void CreateTorrent(string sourcePath, string outputPath, string trackers, string comment, bool isPrivate, int pieceSizeBytes)
    {
        var err = new byte[512];
        if (!GroveBridgeNative.grove_create_torrent(sourcePath, outputPath, trackers, comment, isPrivate, pieceSizeBytes, err, (nuint)err.Length))
            throw new InvalidOperationException(DecodeCString(err));
    }

    public void SaveStateAndResumeData()
    {
        lock (_gate)
        {
            if (_session == IntPtr.Zero) return;
            GroveBridgeNative.grove_session_request_resume_data(_session);
            GroveBridgeNative.grove_session_save_state(_session, _stateDir);
        }
    }

    public void Pause(string id) { lock (_gate) { if (_session != IntPtr.Zero) GroveBridgeNative.grove_torrent_pause(_session, id); } }
    public void Resume(string id) { lock (_gate) { if (_session != IntPtr.Zero) GroveBridgeNative.grove_torrent_resume(_session, id); } }
    public void Recheck(string id) { lock (_gate) { if (_session != IntPtr.Zero) GroveBridgeNative.grove_torrent_recheck(_session, id); } }
    public void Remove(string id, bool deleteFiles) { lock (_gate) { if (_session != IntPtr.Zero) GroveBridgeNative.grove_torrent_remove(_session, id, deleteFiles); } }
    public void SetSequential(string id, bool enabled) { lock (_gate) { if (_session != IntPtr.Zero) GroveBridgeNative.grove_torrent_set_sequential(_session, id, enabled); } }
    public void SetFilePriority(string id, int fileIndex, int priority) { lock (_gate) { if (_session != IntPtr.Zero) GroveBridgeNative.grove_torrent_set_file_priority(_session, id, fileIndex, priority); } }
    public void StartWithPriorities(string id, int[] priorities) { lock (_gate) { if (_session != IntPtr.Zero) GroveBridgeNative.grove_torrent_start_with_priorities(_session, id, priorities, (nuint)priorities.Length); } }
    public void PauseAll() { lock (_gate) { if (_session != IntPtr.Zero) GroveBridgeNative.grove_session_pause_all(_session); } }
    public void ResumeAll() { lock (_gate) { if (_session != IntPtr.Zero) GroveBridgeNative.grove_session_resume_all(_session); } }

    public void Dispose()
    {
        lock (_gate)
        {
            if (_session == IntPtr.Zero) return;
            GroveBridgeNative.grove_session_request_resume_data(_session);
            GroveBridgeNative.grove_session_save_state(_session, _stateDir);
            GroveBridgeNative.grove_session_destroy(_session);
            _session = IntPtr.Zero;
        }
    }

    private static string DecodeCString(byte[] buffer)
    {
        var len = Array.IndexOf(buffer, (byte)0);
        if (len < 0) len = buffer.Length;
        return Encoding.UTF8.GetString(buffer, 0, len);
    }
}
