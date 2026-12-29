using System.Runtime.InteropServices;
using Grove.Windows.Services;
using Grove.Windows.Views;
using Microsoft.UI.Xaml;

namespace Grove.Windows;

public partial class App : Application
{
    [DllImport("user32.dll", CharSet = CharSet.Unicode)]
    private static extern int MessageBoxW(IntPtr hWnd, string text, string caption, uint type);

    private MainWindow? _window;

    public App()
    {
        GroveLog.Write("App constructor start");

        UnhandledException += (_, e) =>
        {
            var msg = $"WinUI UnhandledException:\n{e.Message}\n\n{e.Exception}";
            GroveLog.Write(msg);
            ShowCrashBox(msg);
        };

        AppDomain.CurrentDomain.UnhandledException += (_, e) =>
        {
            var msg = $"AppDomain UnhandledException:\n{e.ExceptionObject}";
            GroveLog.Write(msg);
            ShowCrashBox(msg);
        };

        TaskScheduler.UnobservedTaskException += (_, e) =>
        {
            GroveLog.Write($"UnobservedTaskException:\n{e.Exception}");
            e.SetObserved();
        };

        try
        {
            InitializeComponent();
        }
        catch (Exception ex)
        {
            var msg = $"App InitializeComponent failed:\n{ex}";
            GroveLog.Write(msg);
            ShowCrashBox(msg);
            throw;
        }
    }

    protected override void OnLaunched(LaunchActivatedEventArgs args)
    {
        GroveLog.Write("App OnLaunched");
        try
        {
            _window = new MainWindow();
            _window.Activate();
            GroveLog.Write("MainWindow activated");

            var cmdArgs = Environment.GetCommandLineArgs();
            if (cmdArgs.Length > 1)
            {
                _window.HandleIncomingArgument(cmdArgs[1]);
            }
        }
        catch (Exception ex)
        {
            var msg = $"MainWindow launch failed:\n{ex}";
            GroveLog.Write(msg);
            ShowCrashBox(msg);
            Exit();
        }
    }

    public static void ShowCrashBox(string message)
    {
        try
        {
            var shortMsg = message.Length > 1500 ? message[..1500] + "\n…" : message;
            MessageBoxW(IntPtr.Zero, $"{shortMsg}\n\nLog: {GrovePaths.LogPath}", "Grove — Startup Error", 0x10);
        }
        catch { }
    }
}
