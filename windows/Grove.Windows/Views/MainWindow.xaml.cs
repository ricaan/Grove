using Grove.Windows.Engine;
using Grove.Windows.Models;
using Grove.Windows.Services;
using Grove.Windows.State;
using Microsoft.UI;
using Microsoft.UI.Composition.SystemBackdrops;
using Microsoft.UI.Xaml;
using Microsoft.UI.Xaml.Controls;
using Microsoft.UI.Xaml.Media;

namespace Grove.Windows.Views;

public sealed partial class MainWindow : Window
{
    public TorrentStore Store { get; } = new();
    private readonly DispatcherTimer _timer;
    private string? _selectedTorrentId;
    private bool _filePickerOpen;
    private bool _initialized;

    public MainWindow()
    {
        GroveLog.Write("MainWindow ctor start");
        InitializeComponent();
        try
        {
            ExtendsContentIntoTitleBar = true;
        }
        catch (Exception ex)
        {
            GroveLog.Write($"ExtendsContentIntoTitleBar warning: {ex.Message}");
        }

        ClearGlassToggle.IsOn = Store.Settings.ClearGlass;
        FocusModeToggle.IsOn = Store.Settings.FocusMode;
        HeaderStatsPanel.Visibility = Store.Settings.FocusMode ? Visibility.Collapsed : Visibility.Visible;
        ClearGlassToggle.Toggled += OnClearGlassToggled;
        FocusModeToggle.Toggled += OnFocusModeToggled;
        _initialized = true;

        UpdateGlassBackdrop();
        UpdateFilterPillStyles();

        _timer = new DispatcherTimer { Interval = TimeSpan.FromSeconds(1) };
        _timer.Tick += OnTimerTick;
        _timer.Start();

        Closed += (_, _) =>
        {
            _timer.Stop();
            Store.Dispose();
        };
        GroveLog.Write("MainWindow ctor complete");
    }

    public void HandleIncomingArgument(string arg)
    {
        if (string.IsNullOrWhiteSpace(arg)) return;
        DispatcherQueue.TryEnqueue(async () => await ShowAddDialogAsync(arg));
    }

    private void OnTimerTick(object? sender, object e)
    {
        Store.Tick();
        DownRateText.Text = $"↓ {Formatters.Speed(Store.TotalDownloadRate)}";
        UpRateText.Text = $"↑ {Formatters.Speed(Store.TotalUploadRate)}";
        ActiveCountText.Text = $"{Store.ActiveCount} active";
        EngineStatusText.Text = Store.EngineStatusText;
        EngineStatusText.Foreground = new SolidColorBrush(
            Store.IsFailClosedActive ? ColorHelper.FromArgb(255, 237, 125, 64) : ColorHelper.FromArgb(255, 122, 130, 126)
        );

        CountAllText.Text = Store.CountFor(SidebarFilterKind.All).ToString();
        CountDownloadingText.Text = Store.CountFor(SidebarFilterKind.Downloading).ToString();
        CountSeedingText.Text = Store.CountFor(SidebarFilterKind.Seeding).ToString();
        CountCompletedText.Text = Store.CountFor(SidebarFilterKind.Completed).ToString();
        CountPausedText.Text = Store.CountFor(SidebarFilterKind.Paused).ToString();

        EmptyStateText.Visibility = Store.Torrents.Count == 0 ? Visibility.Visible : Visibility.Collapsed;

        if (_selectedTorrentId is not null)
        {
            UpdateDetailPanel(_selectedTorrentId);
        }

        if (!_filePickerOpen && Store.PendingFileSelectionTorrentId is { } tid)
        {
            var item = Store.AllTorrents.FirstOrDefault(t => t.Id == tid);
            if (item is not null && item.Files.Count > 0)
            {
                _ = ShowFileSelectionDialogAsync(item);
            }
        }
    }

    private void UpdateGlassBackdrop()
    {
        try
        {
            SystemBackdrop = Store.Settings.ClearGlass
                ? new DesktopAcrylicBackdrop()
                : new MicaBackdrop { Kind = MicaKind.BaseAlt };
        }
        catch (Exception ex)
        {
            GroveLog.Write($"SystemBackdrop fallback (VM/OS may not support Mica/Acrylic): {ex.Message}");
        }
        SidebarGrid.Background = new SolidColorBrush(
            Store.Settings.ClearGlass
                ? ColorHelper.FromArgb(0x28, 0x15, 0x19, 0x17)
                : ColorHelper.FromArgb(0x66, 0x15, 0x19, 0x17)
        );
    }

    private void UpdateFilterPillStyles()
    {
        var buttons = new (Button Btn, SidebarFilterKind Kind)[]
        {
            (FilterAllBtn, SidebarFilterKind.All),
            (FilterDownloadingBtn, SidebarFilterKind.Downloading),
            (FilterSeedingBtn, SidebarFilterKind.Seeding),
            (FilterCompletedBtn, SidebarFilterKind.Completed),
            (FilterPausedBtn, SidebarFilterKind.Paused),
        };
        foreach (var (btn, kind) in buttons)
        {
            var active = Store.FilterKind == kind;
            btn.Background = active
                ? (Brush)Application.Current.Resources["GroveActivePillBrush"]
                : new SolidColorBrush(Colors.Transparent);
            btn.Foreground = active
                ? (Brush)Application.Current.Resources["GroveActivePillTextBrush"]
                : new SolidColorBrush(ColorHelper.FromArgb(255, 241, 241, 236));
        }
        HeaderTitleText.Text = Store.FilterKind.ToString();
    }

    private void OnRailTransfersClick(object sender, RoutedEventArgs e)
    {
        Store.FilterKind = SidebarFilterKind.All;
        UpdateFilterPillStyles();
        Store.RefreshFiltered();
    }

    private void OnFilterClick(object sender, RoutedEventArgs e)
    {
        if (sender is Button { Tag: string tag } && Enum.TryParse<SidebarFilterKind>(tag, out var kind))
        {
            Store.FilterKind = kind;
            UpdateFilterPillStyles();
            Store.RefreshFiltered();
        }
    }

    private void OnSearchChanged(object sender, TextChangedEventArgs e)
    {
        Store.SearchQuery = SearchBox.Text;
        Store.RefreshFiltered();
    }

    private void OnClearGlassToggled(object sender, RoutedEventArgs e)
    {
        if (!_initialized) return;
        Store.Settings.ClearGlass = ClearGlassToggle.IsOn;
        Store.SaveSettings();
        UpdateGlassBackdrop();
    }

    private void OnFocusModeToggled(object sender, RoutedEventArgs e)
    {
        if (!_initialized) return;
        Store.Settings.FocusMode = FocusModeToggle.IsOn;
        HeaderStatsPanel.Visibility = Store.Settings.FocusMode ? Visibility.Collapsed : Visibility.Visible;
        Store.SaveSettings();
    }

    private void OnToggleAltLimitsClick(object sender, RoutedEventArgs e)
    {
        Store.Settings.UseAltSpeedLimits = !Store.Settings.UseAltSpeedLimits;
        Store.SaveSettings();
        AltLimitsBtn.Foreground = Store.Settings.UseAltSpeedLimits
            ? (Brush)Application.Current.Resources["GroveOrangeBrush"]
            : new SolidColorBrush(ColorHelper.FromArgb(255, 241, 241, 236));
    }

    private void OnPauseAllClick(object sender, RoutedEventArgs e) => Store.PauseAll();
    private void OnResumeAllClick(object sender, RoutedEventArgs e) => Store.ResumeAll();

    private void OnPauseRowClick(object sender, RoutedEventArgs e)
    {
        if (sender is Button { Tag: string id }) Store.Pause(id);
    }

    private void OnResumeRowClick(object sender, RoutedEventArgs e)
    {
        if (sender is Button { Tag: string id }) Store.Resume(id);
    }

    private void OnDetailsRowClick(object sender, RoutedEventArgs e)
    {
        if (sender is Button { Tag: string id })
        {
            _selectedTorrentId = id;
            DetailColumn.Width = new GridLength(320);
            DetailPanel.Visibility = Visibility.Visible;
            UpdateDetailPanel(id);
        }
    }

    private async void OnChooseFilesClick(object sender, RoutedEventArgs e)
    {
        if (sender is Button { Tag: string id })
        {
            var item = Store.AllTorrents.FirstOrDefault(t => t.Id == id);
            if (item is not null) await ShowFileSelectionDialogAsync(item);
        }
    }

    private void OnCloseDetailsClick(object sender, RoutedEventArgs e)
    {
        _selectedTorrentId = null;
        DetailColumn.Width = new GridLength(0);
        DetailPanel.Visibility = Visibility.Collapsed;
    }

    private void OnRecheckSelectedClick(object sender, RoutedEventArgs e)
    {
        if (_selectedTorrentId is not null) Store.Recheck(_selectedTorrentId);
    }

    private void OnRemoveSelectedClick(object sender, RoutedEventArgs e)
    {
        if (_selectedTorrentId is not null)
        {
            Store.Remove(_selectedTorrentId, deleteFiles: false);
            OnCloseDetailsClick(sender, e);
        }
    }

    private void UpdateDetailPanel(string id)
    {
        var item = Store.AllTorrents.FirstOrDefault(t => t.Id == id);
        if (item is null) return;
        DetailTitle.Text = item.Name;
        DetailStats.Text =
            $"{item.StateLabel} · {Formatters.Percent(item.Progress)}\n" +
            $"↓ {Formatters.Speed(item.DownloadRate)}  ↑ {Formatters.Speed(item.UploadRate)}\n" +
            $"Downloaded: {Formatters.Bytes(item.DownloadedBytes)} / {Formatters.Bytes(item.TotalSize)}\n" +
            $"Seeds: {item.SeedsConnected} ({item.SeedsTotal}) · Peers: {item.PeersConnected} ({item.PeersTotal})\n" +
            $"ETA: {Formatters.Eta(item.EtaSeconds)} · Ratio: {item.Ratio:0.00}\n" +
            $"Save path: {item.SavePath}";

        DetailFilesList.Items.Clear();
        foreach (var f in item.Files)
        {
            DetailFilesList.Items.Add(new TextBlock
            {
                Text = $"{f.FileName} ({Formatters.Bytes(f.Size)}) — {Formatters.Percent(f.Progress)}",
                FontSize = 11.5,
                Margin = new Thickness(0, 0, 0, 4),
                TextTrimming = TextTrimming.CharacterEllipsis
            });
        }
    }

    private async void OnOpenAddClick(object sender, RoutedEventArgs e) => await ShowAddDialogAsync(string.Empty);

    private async Task ShowAddDialogAsync(string initialSource)
    {
        var sourceBox = new TextBox { PlaceholderText = "magnet:?xt=urn:btih:… or .torrent path / URL", Text = initialSource };
        var saveBox = new TextBox { Text = Store.Settings.DefaultSavePath };
        var catBox = new TextBox { PlaceholderText = "Optional category" };
        var seqCheck = new CheckBox { Content = "Sequential download" };
        var pausedCheck = new CheckBox { Content = "Start paused" };
        var metaCheck = new CheckBox { Content = "Pick files after metadata loads", IsChecked = true };
        var errorText = new TextBlock { Foreground = new SolidColorBrush(ColorHelper.FromArgb(255, 236, 136, 132)), TextWrapping = TextWrapping.Wrap, Visibility = Visibility.Collapsed };

        var panel = new StackPanel { Spacing = 10, Width = 440 };
        panel.Children.Add(new TextBlock { Text = "MAGNET, URL, OR .TORRENT FILE", FontSize = 10, Opacity = 0.6 });
        panel.Children.Add(sourceBox);
        panel.Children.Add(new TextBlock { Text = "SAVE FOLDER", FontSize = 10, Opacity = 0.6 });
        panel.Children.Add(saveBox);
        panel.Children.Add(new TextBlock { Text = "CATEGORY (OPTIONAL)", FontSize = 10, Opacity = 0.6 });
        panel.Children.Add(catBox);
        panel.Children.Add(seqCheck);
        panel.Children.Add(pausedCheck);
        panel.Children.Add(metaCheck);
        panel.Children.Add(new TextBlock { Text = "Magnet file lists appear after adding and fetching metadata.", FontSize = 11.5, Opacity = 0.65 });
        panel.Children.Add(errorText);

        var dialog = new ContentDialog
        {
            Title = "Add Torrent",
            Content = panel,
            PrimaryButtonText = "Add Transfer",
            CloseButtonText = "Cancel",
            DefaultButton = ContentDialogButton.Primary,
            XamlRoot = Content.XamlRoot
        };

        dialog.PrimaryButtonClick += async (_, args) =>
        {
            var deferral = args.GetDeferral();
            try
            {
                var src = sourceBox.Text.Trim();
                var isMagnet = src.StartsWith("magnet:", StringComparison.OrdinalIgnoreCase);
                await Store.AddTorrentAsync(
                    src,
                    saveBox.Text.Trim(),
                    string.IsNullOrWhiteSpace(catBox.Text) ? null : catBox.Text.Trim(),
                    seqCheck.IsChecked == true,
                    pausedCheck.IsChecked == true,
                    isMagnet && metaCheck.IsChecked == true
                );
            }
            catch (Exception ex)
            {
                errorText.Text = ex.Message;
                errorText.Visibility = Visibility.Visible;
                args.Cancel = true;
            }
            finally
            {
                deferral.Complete();
            }
        };

        await dialog.ShowAsync();
    }

    private async Task ShowFileSelectionDialogAsync(TorrentItem item)
    {
        _filePickerOpen = true;
        try
        {
            var checks = new List<(int Id, CheckBox Box)>();
            var listPanel = new StackPanel { Spacing = 6 };
            foreach (var f in item.Files.OrderBy(f => f.Id))
            {
                var cb = new CheckBox { Content = $"{f.Path} ({Formatters.Bytes(f.Size)})", IsChecked = true };
                checks.Add((f.Id, cb));
                listPanel.Children.Add(cb);
            }

            var dialog = new ContentDialog
            {
                Title = "Select Files to Download",
                Content = new ScrollViewer { Content = listPanel, MaxHeight = 320, Width = 460 },
                PrimaryButtonText = "Start Download",
                CloseButtonText = "Keep Paused",
                DefaultButton = ContentDialogButton.Primary,
                XamlRoot = Content.XamlRoot
            };

            var res = await dialog.ShowAsync();
            if (res == ContentDialogResult.Primary)
            {
                var prios = checks.Select(c => c.Box.IsChecked == true ? 4 : 0).ToArray();
                Store.ConfirmMagnetFiles(item.Id, prios);
            }
            else
            {
                Store.PendingFileSelectionTorrentId = null;
            }
        }
        finally
        {
            _filePickerOpen = false;
        }
    }

    private async void OnOpenCreateTorrentClick(object sender, RoutedEventArgs e)
    {
        var srcBox = new TextBox { PlaceholderText = @"C:\path\to\file-or-folder" };
        var outBox = new TextBox { PlaceholderText = @"C:\path\to\output.torrent" };
        var trackersBox = new TextBox { Text = "udp://tracker.opentrackr.org:1337/announce", AcceptsReturn = true, Height = 70 };
        var commentBox = new TextBox { PlaceholderText = "Optional comment" };
        var privateCheck = new CheckBox { Content = "Private torrent" };
        var errText = new TextBlock { Foreground = new SolidColorBrush(ColorHelper.FromArgb(255, 236, 136, 132)), Visibility = Visibility.Collapsed };

        var panel = new StackPanel { Spacing = 8, Width = 440 };
        panel.Children.Add(new TextBlock { Text = "SOURCE FILE OR FOLDER", FontSize = 10, Opacity = 0.6 });
        panel.Children.Add(srcBox);
        panel.Children.Add(new TextBlock { Text = "OUTPUT .TORRENT PATH", FontSize = 10, Opacity = 0.6 });
        panel.Children.Add(outBox);
        panel.Children.Add(new TextBlock { Text = "TRACKERS (ONE PER LINE)", FontSize = 10, Opacity = 0.6 });
        panel.Children.Add(trackersBox);
        panel.Children.Add(commentBox);
        panel.Children.Add(privateCheck);
        panel.Children.Add(errText);

        var dialog = new ContentDialog
        {
            Title = "Create .torrent File",
            Content = panel,
            PrimaryButtonText = "Create",
            CloseButtonText = "Cancel",
            XamlRoot = Content.XamlRoot
        };

        dialog.PrimaryButtonClick += async (_, args) =>
        {
            var deferral = args.GetDeferral();
            try
            {
                await Task.Run(() => LibtorrentEngine.CreateTorrent(
                    srcBox.Text.Trim(), outBox.Text.Trim(), trackersBox.Text, commentBox.Text, privateCheck.IsChecked == true, 512 * 1024));
            }
            catch (Exception ex)
            {
                errText.Text = ex.Message;
                errText.Visibility = Visibility.Visible;
                args.Cancel = true;
            }
            finally
            {
                deferral.Complete();
            }
        };

        await dialog.ShowAsync();
    }

    private async void OnOpenSettingsClick(object sender, RoutedEventArgs e)
    {
        var saveBox = new TextBox { Text = Store.Settings.DefaultSavePath };
        var portBox = new TextBox { Text = Store.Settings.ListenPort.ToString() };
        var ifaceBox = new ComboBox { HorizontalAlignment = HorizontalAlignment.Stretch };
        var ifaces = NetworkInterfaces.ActiveNames();
        if (!ifaces.Contains(Store.Settings.BoundInterface)) ifaces.Add(Store.Settings.BoundInterface);
        foreach (var iface in ifaces) ifaceBox.Items.Add(iface);
        ifaceBox.SelectedItem = Store.Settings.BoundInterface;

        var killSwitchCheck = new CheckBox { Content = "Fail-closed: pause all traffic if bound interface drops", IsChecked = Store.Settings.PauseOnInterfaceDrop };
        var dhtCheck = new CheckBox { Content = "DHT", IsChecked = Store.Settings.EnableDHT };
        var upnpCheck = new CheckBox { Content = "UPnP / NAT-PMP", IsChecked = Store.Settings.EnableUPnP };
        var lpdCheck = new CheckBox { Content = "Local Peer Discovery", IsChecked = Store.Settings.EnableLPD };
        var sleepCheck = new CheckBox { Content = "Prevent sleep while active", IsChecked = Store.Settings.PreventSleepWhileActive };

        var panel = new StackPanel { Spacing = 10, Width = 440 };
        panel.Children.Add(new TextBlock { Text = "DEFAULT SAVE FOLDER", FontSize = 10, Opacity = 0.6 });
        panel.Children.Add(saveBox);
        panel.Children.Add(new TextBlock { Text = "LISTEN PORT", FontSize = 10, Opacity = 0.6 });
        panel.Children.Add(portBox);
        panel.Children.Add(new TextBlock { Text = "BIND TO NETWORK INTERFACE (Any = fail-closed off)", FontSize = 10, Opacity = 0.6 });
        panel.Children.Add(ifaceBox);
        panel.Children.Add(killSwitchCheck);
        panel.Children.Add(dhtCheck);
        panel.Children.Add(upnpCheck);
        panel.Children.Add(lpdCheck);
        panel.Children.Add(sleepCheck);

        var dialog = new ContentDialog
        {
            Title = "Settings",
            Content = panel,
            PrimaryButtonText = "Save",
            CloseButtonText = "Cancel",
            XamlRoot = Content.XamlRoot
        };

        if (await dialog.ShowAsync() == ContentDialogResult.Primary)
        {
            Store.Settings.DefaultSavePath = saveBox.Text.Trim();
            if (int.TryParse(portBox.Text, out var p) && p > 0) Store.Settings.ListenPort = p;
            Store.Settings.BoundInterface = ifaceBox.SelectedItem?.ToString() ?? "Any";
            Store.Settings.PauseOnInterfaceDrop = killSwitchCheck.IsChecked == true;
            Store.Settings.EnableDHT = dhtCheck.IsChecked == true;
            Store.Settings.EnableUPnP = upnpCheck.IsChecked == true;
            Store.Settings.EnableLPD = lpdCheck.IsChecked == true;
            Store.Settings.PreventSleepWhileActive = sleepCheck.IsChecked == true;
            Store.SaveSettings();
        }
    }
}
