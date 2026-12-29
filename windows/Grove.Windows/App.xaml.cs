using Grove.Windows.Views;
using Microsoft.UI.Xaml;

namespace Grove.Windows;

public partial class App : Application
{
    private MainWindow? _window;

    public App()
    {
        InitializeComponent();
    }

    protected override void OnLaunched(LaunchActivatedEventArgs args)
    {
        _window = new MainWindow();
        _window.Activate();

        var cmdArgs = Environment.GetCommandLineArgs();
        if (cmdArgs.Length > 1)
        {
            _window.HandleIncomingArgument(cmdArgs[1]);
        }
    }
}
