using Grove.Windows.Engine;
using Grove.Windows.Models;
using Grove.Windows.Services;
using Grove.Windows.State;
using Microsoft.UI;
using Microsoft.UI.Composition.SystemBackdrops;
using Microsoft.UI.Text;
using Microsoft.UI.Windowing;
using Microsoft.UI.Xaml;
using Microsoft.UI.Xaml.Controls;
using Microsoft.UI.Xaml.Media;
using Windows.UI;

namespace Grove.Windows.Views;

public sealed partial class MainWindow : Window
{
    public TorrentStore Store { get; }
    private readonly DispatcherTimer _timer;
    private string? _selectedTorrentId;
    private bool _filePickerOpen;

    // UI references
    private Grid _sidebarGrid = null!;
    private TextBox _searchBox = null!;
    private StackPanel _headerStatsPanel = null!;
    private TextBlock _headerTitleText = null!;
    private TextBlock _downRateText = null!;
    private TextBlock _upRateText = null!;
    private TextBlock _activeCountText = null!;
    private TextBlock _engineStatusText = null!;
    private TextBlock _emptyStateText = null!;
    private StackPanel _torrentListPanel = null!;
    private ColumnDefinition _detailColumn = null!;
    private Border _detailPanel = null!;
    private TextBlock _detailTitle = null!;
    private TextBlock _detailStats = null!;
    private StackPanel _detailFilesPanel = null!;
    private ToggleSwitch _clearGlassToggle = null!;
    private ToggleSwitch _focusModeToggle = null!;
    private Button _altLimitsBtn = null!;
    private readonly Dictionary<SidebarFilterKind, (Button Btn, TextBlock Count)> _filterButtons = new();

    private static SolidColorBrush HexBrush(byte a, byte r, byte g, byte b) =>
        new(Color.FromArgb(a, r, g, b));

    private static readonly SolidColorBrush CanvasBrush = HexBrush(0xFF, 0x0C, 0x0E, 0x0D);
    private static readonly SolidColorBrush CardBrush = HexBrush(0x0D, 0xFF, 0xFF, 0xFF);
    private static readonly SolidColorBrush BorderSoftBrush = HexBrush(0x16, 0xFF, 0xFF, 0xFF);
    private static readonly SolidColorBrush ActivePillBrush = HexBrush(0xFF, 0xF1, 0xF0, 0xEB);
    private static readonly SolidColorBrush ActivePillTextBrush = HexBrush(0xFF, 0x17, 0x1A, 0x18);
    private static readonly SolidColorBrush TextPrimaryBrush = HexBrush(0xFF, 0xF1, 0xF1, 0xEC);
    private static readonly SolidColorBrush TextSecondaryBrush = HexBrush(0xFF, 0xB0, 0xB8, 0xB4);
    private static readonly SolidColorBrush TextMutedBrush = HexBrush(0xFF, 0x7A, 0x82, 0x7E);
    private static readonly SolidColorBrush ForestBrush = HexBrush(0xFF, 0x73, 0xA3, 0x8A);
    private static readonly SolidColorBrush DuskBrush = HexBrush(0xFF, 0x7D, 0x9C, 0xB0);
    private static readonly SolidColorBrush OrangeBrush = HexBrush(0xFF, 0xED, 0x7D, 0x40);
    private static readonly SolidColorBrush DangerBgBrush = HexBrush(0x28, 0xD6, 0x5C, 0x57);
    private static readonly SolidColorBrush DangerFgBrush = HexBrush(0xFF, 0xEC, 0x88, 0x84);

    public MainWindow()
    {
        GroveLog.Write("MainWindow ctor start");
        Store = new TorrentStore();
        GroveLog.Write("MainWindow InitializeComponent start");
        InitializeComponent();
        GroveLog.Write("MainWindow BuildLayout start");
        BuildLayout();

        try
        {
            RootGrid.RequestedTheme = ElementTheme.Dark;
            ExtendsContentIntoTitleBar = true;
            ConfigureTitleBarColors();
        }
        catch (Exception ex)
        {
            GroveLog.Write($"TitleBar setup warning: {ex.Message}");
        }

        UpdateGlassBackdrop();
        UpdateFilterPillStyles();
        RenderTorrentList();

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

    private void ConfigureTitleBarColors()
    {
        if (!AppWindowTitleBar.IsCustomizationSupported()) return;
        var titleBar = AppWindow.TitleBar;
        titleBar.ExtendsContentIntoTitleBar = true;
        titleBar.BackgroundColor = Colors.Transparent;
        titleBar.InactiveBackgroundColor = Colors.Transparent;
        titleBar.ButtonBackgroundColor = Colors.Transparent;
        titleBar.ButtonInactiveBackgroundColor = Colors.Transparent;
        titleBar.ButtonForegroundColor = Color.FromArgb(0xFF, 0xF1, 0xF1, 0xEC);
        titleBar.ButtonInactiveForegroundColor = Color.FromArgb(0xFF, 0x7A, 0x82, 0x7E);
        titleBar.ButtonHoverForegroundColor = Colors.White;
        titleBar.ButtonHoverBackgroundColor = Color.FromArgb(0x1C, 0xFF, 0xFF, 0xFF);
        titleBar.ButtonPressedForegroundColor = Colors.White;
        titleBar.ButtonPressedBackgroundColor = Color.FromArgb(0x2E, 0xFF, 0xFF, 0xFF);
    }

    private void BuildLayout()
    {
        RootGrid.ColumnDefinitions.Add(new ColumnDefinition { Width = new GridLength(64) });
        RootGrid.ColumnDefinitions.Add(new ColumnDefinition { Width = new GridLength(228) });
        RootGrid.ColumnDefinitions.Add(new ColumnDefinition { Width = new GridLength(1, GridUnitType.Star) });

        // --- Column 0: Icon Rail ---
        var railGrid = new Grid
        {
            Background = HexBrush(0x52, 0x11, 0x14, 0x13),
            BorderBrush = BorderSoftBrush,
            BorderThickness = new Thickness(0, 0, 1, 0)
        };
        var railStack = new StackPanel { Spacing = 12, Margin = new Thickness(0, 42, 0, 14) };

        // Three-tree Grove emblem
        var logoBars = new StackPanel
        {
            Orientation = Orientation.Horizontal,
            Spacing = 2,
            HorizontalAlignment = HorizontalAlignment.Center,
            VerticalAlignment = VerticalAlignment.Center
        };
        logoBars.Children.Add(new Border { Width = 4, Height = 11, CornerRadius = new CornerRadius(2), Background = HexBrush(0xAA, 0x17, 0x1A, 0x18), Margin = new Thickness(0, 4, 0, 0) });
        logoBars.Children.Add(new Border { Width = 5, Height = 16, CornerRadius = new CornerRadius(2.5), Background = ActivePillTextBrush });
        logoBars.Children.Add(new Border { Width = 4, Height = 13, CornerRadius = new CornerRadius(2), Background = HexBrush(0xAA, 0x17, 0x1A, 0x18), Margin = new Thickness(0, 3, 0, 0) });

        railStack.Children.Add(new Border
        {
            Width = 34,
            Height = 34,
            CornerRadius = new CornerRadius(10),
            Background = ActivePillBrush,
            HorizontalAlignment = HorizontalAlignment.Center,
            Child = logoBars
        });

        var transfersBtn = MakeRailButton("\uE8FD", "Transfers", HexBrush(0x24, 0xFF, 0xFF, 0xFF));
        transfersBtn.Click += (_, _) =>
        {
            Store.FilterKind = SidebarFilterKind.All;
            UpdateFilterPillStyles();
            Store.RefreshFiltered();
            RenderTorrentList();
        };
        var createBtn = MakeRailButton("\uE8E5", "Create .torrent", new SolidColorBrush(Colors.Transparent));
        createBtn.Click += OnOpenCreateTorrentClick;
        var settingsBtn = MakeRailButton("\uE713", "Settings", new SolidColorBrush(Colors.Transparent));
        settingsBtn.Click += OnOpenSettingsClick;

        railStack.Children.Add(transfersBtn);
        railStack.Children.Add(createBtn);
        railStack.Children.Add(settingsBtn);
        railGrid.Children.Add(railStack);
        Grid.SetColumn(railGrid, 0);
        RootGrid.Children.Add(railGrid);

        // --- Column 1: Frosted Sidebar ---
        _sidebarGrid = new Grid
        {
            Background = HexBrush(0x52, 0x15, 0x19, 0x17),
            BorderBrush = BorderSoftBrush,
            BorderThickness = new Thickness(0, 0, 1, 0),
            Padding = new Thickness(14, 42, 14, 16)
        };
        _sidebarGrid.RowDefinitions.Add(new RowDefinition { Height = GridLength.Auto });
        _sidebarGrid.RowDefinitions.Add(new RowDefinition { Height = GridLength.Auto });
        _sidebarGrid.RowDefinitions.Add(new RowDefinition { Height = new GridLength(1, GridUnitType.Star) });
        _sidebarGrid.RowDefinitions.Add(new RowDefinition { Height = GridLength.Auto });

        _searchBox = new TextBox
        {
            PlaceholderText = "Search torrents…",
            CornerRadius = new CornerRadius(10),
            Background = HexBrush(0x16, 0xFF, 0xFF, 0xFF),
            BorderBrush = BorderSoftBrush
        };
        _searchBox.TextChanged += (_, _) =>
        {
            Store.SearchQuery = _searchBox.Text;
            Store.RefreshFiltered();
            RenderTorrentList();
        };
        Grid.SetRow(_searchBox, 0);
        _sidebarGrid.Children.Add(_searchBox);

        var brandRow = new Grid { Margin = new Thickness(2, 16, 2, 10) };
        brandRow.Children.Add(new TextBlock
        {
            Text = "Grove",
            FontSize = 17,
            FontWeight = FontWeights.SemiBold,
            Foreground = TextPrimaryBrush,
            VerticalAlignment = VerticalAlignment.Center
        });
        var miniAddBtn = new Button
        {
            Content = new FontIcon { Glyph = "\uE710", FontSize = 11 },
            HorizontalAlignment = HorizontalAlignment.Right,
            Width = 26,
            Height = 26,
            Padding = new Thickness(0),
            CornerRadius = new CornerRadius(13),
            Background = HexBrush(0x18, 0xFF, 0xFF, 0xFF),
            BorderThickness = new Thickness(0)
        };
        miniAddBtn.Click += OnOpenAddClick;
        brandRow.Children.Add(miniAddBtn);
        Grid.SetRow(brandRow, 1);
        _sidebarGrid.Children.Add(brandRow);

        var navStack = new StackPanel { Spacing = 4 };
        navStack.Children.Add(MakeSectionHeader("TRANSFERS"));
        AddFilterButton(navStack, SidebarFilterKind.All, "All");
        AddFilterButton(navStack, SidebarFilterKind.Downloading, "Downloading");
        AddFilterButton(navStack, SidebarFilterKind.Seeding, "Seeding");
        AddFilterButton(navStack, SidebarFilterKind.Completed, "Completed");
        AddFilterButton(navStack, SidebarFilterKind.Paused, "Paused");

        navStack.Children.Add(MakeSectionHeader("TOOLS", new Thickness(8, 16, 0, 4)));
        var toolCreateBtn = MakeSidebarAction("Create .torrent");
        toolCreateBtn.Click += OnOpenCreateTorrentClick;
        _altLimitsBtn = MakeSidebarAction("Alt Speed Limits");
        _altLimitsBtn.Click += OnToggleAltLimitsClick;
        navStack.Children.Add(toolCreateBtn);
        navStack.Children.Add(_altLimitsBtn);

        Grid.SetRow(navStack, 2);
        _sidebarGrid.Children.Add(navStack);

        var prefsStack = new StackPanel
        {
            Spacing = 6,
            Padding = new Thickness(4, 10, 4, 0),
            BorderBrush = BorderSoftBrush,
            BorderThickness = new Thickness(0, 1, 0, 0)
        };
        prefsStack.Children.Add(MakeSectionHeader("PREFERENCES", new Thickness(4, 0, 0, 2)));
        _clearGlassToggle = new ToggleSwitch { Header = "Clear glass", IsOn = Store.Settings.ClearGlass };
        _focusModeToggle = new ToggleSwitch { Header = "Focus mode", IsOn = Store.Settings.FocusMode };
        _clearGlassToggle.Toggled += (_, _) =>
        {
            Store.Settings.ClearGlass = _clearGlassToggle.IsOn;
            Store.SaveSettings();
            UpdateGlassBackdrop();
        };
        _focusModeToggle.Toggled += (_, _) =>
        {
            Store.Settings.FocusMode = _focusModeToggle.IsOn;
            _headerStatsPanel.Visibility = Store.Settings.FocusMode ? Visibility.Collapsed : Visibility.Visible;
            Store.SaveSettings();
        };
        prefsStack.Children.Add(_clearGlassToggle);
        prefsStack.Children.Add(_focusModeToggle);
        Grid.SetRow(prefsStack, 3);
        _sidebarGrid.Children.Add(prefsStack);

        Grid.SetColumn(_sidebarGrid, 1);
        RootGrid.Children.Add(_sidebarGrid);

        // --- Column 2: Solid Near-Black Workspace ---
        var mainGrid = new Grid { Background = CanvasBrush };
        mainGrid.RowDefinitions.Add(new RowDefinition { Height = GridLength.Auto });
        mainGrid.RowDefinitions.Add(new RowDefinition { Height = new GridLength(1, GridUnitType.Star) });

        var headerGrid = new Grid
        {
            Padding = new Thickness(24, 38, 24, 14),
            BorderBrush = BorderSoftBrush,
            BorderThickness = new Thickness(0, 0, 0, 1)
        };
        var titleStack = new StackPanel { Spacing = 3 };
        _headerTitleText = new TextBlock { Text = "All", FontSize = 22, FontWeight = FontWeights.SemiBold, Foreground = TextPrimaryBrush };
        _headerStatsPanel = new StackPanel
        {
            Orientation = Orientation.Horizontal,
            Spacing = 14,
            Visibility = Store.Settings.FocusMode ? Visibility.Collapsed : Visibility.Visible
        };
        _downRateText = new TextBlock { Text = "↓ 0 KB/s", FontSize = 12, Foreground = ForestBrush };
        _upRateText = new TextBlock { Text = "↑ 0 KB/s", FontSize = 12, Foreground = DuskBrush };
        _activeCountText = new TextBlock { Text = "0 active", FontSize = 12, Foreground = TextMutedBrush };
        _engineStatusText = new TextBlock { Text = Store.EngineStatusText, FontSize = 12, Foreground = TextMutedBrush };
        _headerStatsPanel.Children.Add(_downRateText);
        _headerStatsPanel.Children.Add(_upRateText);
        _headerStatsPanel.Children.Add(_activeCountText);
        _headerStatsPanel.Children.Add(_engineStatusText);
        titleStack.Children.Add(_headerTitleText);
        titleStack.Children.Add(_headerStatsPanel);
        headerGrid.Children.Add(titleStack);

        var toolbarButtons = new StackPanel
        {
            Orientation = Orientation.Horizontal,
            Spacing = 8,
            HorizontalAlignment = HorizontalAlignment.Right,
            VerticalAlignment = VerticalAlignment.Center
        };
        var pauseAllBtn = new Button { Content = "Pause All", CornerRadius = new CornerRadius(9), Background = HexBrush(0x10, 0xFF, 0xFF, 0xFF), BorderBrush = BorderSoftBrush };
        pauseAllBtn.Click += (_, _) => Store.PauseAll();
        var resumeAllBtn = new Button { Content = "Resume All", CornerRadius = new CornerRadius(9), Background = HexBrush(0x10, 0xFF, 0xFF, 0xFF), BorderBrush = BorderSoftBrush };
        resumeAllBtn.Click += (_, _) => Store.ResumeAll();
        var addBtn = new Button
        {
            Content = "+ Add",
            CornerRadius = new CornerRadius(9),
            Background = ActivePillBrush,
            Foreground = ActivePillTextBrush,
            FontWeight = FontWeights.SemiBold,
            Padding = new Thickness(14, 6, 14, 6)
        };
        addBtn.Click += OnOpenAddClick;
        toolbarButtons.Children.Add(pauseAllBtn);
        toolbarButtons.Children.Add(resumeAllBtn);
        toolbarButtons.Children.Add(addBtn);
        headerGrid.Children.Add(toolbarButtons);
        Grid.SetRow(headerGrid, 0);
        mainGrid.Children.Add(headerGrid);

        var contentGrid = new Grid();
        contentGrid.ColumnDefinitions.Add(new ColumnDefinition { Width = new GridLength(1, GridUnitType.Star) });
        _detailColumn = new ColumnDefinition { Width = new GridLength(0) };
        contentGrid.ColumnDefinitions.Add(_detailColumn);

        var listScroll = new ScrollViewer { Padding = new Thickness(24, 16, 24, 24) };
        var listOuter = new StackPanel { Spacing = 12 };
        _emptyStateText = new TextBlock
        {
            Text = "No transfers yet — click + Add or pass a .torrent / magnet link.",
            Foreground = TextMutedBrush,
            HorizontalAlignment = HorizontalAlignment.Center,
            Margin = new Thickness(0, 60, 0, 0),
            FontSize = 14
        };
        _torrentListPanel = new StackPanel { Spacing = 10 };
        listOuter.Children.Add(_emptyStateText);
        listOuter.Children.Add(_torrentListPanel);
        listScroll.Content = listOuter;
        Grid.SetColumn(listScroll, 0);
        contentGrid.Children.Add(listScroll);

        // Detail Inspector
        _detailPanel = new Border
        {
            Background = HexBrush(0xFF, 0x12, 0x15, 0x14),
            BorderBrush = BorderSoftBrush,
            BorderThickness = new Thickness(1, 0, 0, 0),
            Padding = new Thickness(18),
            Visibility = Visibility.Collapsed
        };
        var detailStack = new StackPanel { Spacing = 12 };
        var detailHeader = new Grid();
        _detailTitle = new TextBlock { FontSize = 15, FontWeight = FontWeights.SemiBold, Foreground = TextPrimaryBrush, TextWrapping = TextWrapping.Wrap, Margin = new Thickness(0, 0, 32, 0) };
        var closeDetailBtn = new Button { Content = "✕", HorizontalAlignment = HorizontalAlignment.Right, Background = new SolidColorBrush(Colors.Transparent), BorderThickness = new Thickness(0) };
        closeDetailBtn.Click += (_, _) => CloseDetails();
        detailHeader.Children.Add(_detailTitle);
        detailHeader.Children.Add(closeDetailBtn);
        _detailStats = new TextBlock { FontSize = 12, Foreground = TextSecondaryBrush, TextWrapping = TextWrapping.Wrap };
        var detailActions = new StackPanel { Orientation = Orientation.Horizontal, Spacing = 8 };
        var recheckBtn = new Button { Content = "Force Recheck", CornerRadius = new CornerRadius(8), Background = HexBrush(0x14, 0xFF, 0xFF, 0xFF) };
        recheckBtn.Click += (_, _) => { if (_selectedTorrentId is not null) Store.Recheck(_selectedTorrentId); };
        var removeBtn = new Button { Content = "Remove", CornerRadius = new CornerRadius(8), Background = DangerBgBrush, Foreground = DangerFgBrush };
        removeBtn.Click += (_, _) =>
        {
            if (_selectedTorrentId is not null)
            {
                Store.Remove(_selectedTorrentId, deleteFiles: false);
                CloseDetails();
                RenderTorrentList();
            }
        };
        detailActions.Children.Add(recheckBtn);
        detailActions.Children.Add(removeBtn);
        _detailFilesPanel = new StackPanel { Spacing = 4 };
        detailStack.Children.Add(detailHeader);
        detailStack.Children.Add(_detailStats);
        detailStack.Children.Add(detailActions);
        detailStack.Children.Add(MakeSectionHeader("FILES", new Thickness(0, 6, 0, 0)));
        detailStack.Children.Add(new ScrollViewer { MaxHeight = 340, Content = _detailFilesPanel });
        _detailPanel.Child = detailStack;
        Grid.SetColumn(_detailPanel, 1);
        contentGrid.Children.Add(_detailPanel);

        Grid.SetRow(contentGrid, 1);
        mainGrid.Children.Add(contentGrid);
        Grid.SetColumn(mainGrid, 2);
        RootGrid.Children.Add(mainGrid);
    }

    private Button MakeRailButton(string glyph, string tooltip, Brush bg)
    {
        var btn = new Button
        {
            Content = new FontIcon { Glyph = glyph, FontSize = 15 },
            Background = bg,
            BorderThickness = new Thickness(0),
            CornerRadius = new CornerRadius(10),
            Width = 38,
            Height = 38,
            HorizontalAlignment = HorizontalAlignment.Center
        };
        ToolTipService.SetToolTip(btn, tooltip);
        return btn;
    }

    private TextBlock MakeSectionHeader(string text, Thickness? margin = null) => new()
    {
        Text = text,
        FontSize = 10,
        FontWeight = FontWeights.SemiBold,
        CharacterSpacing = 100,
        Foreground = TextMutedBrush,
        Margin = margin ?? new Thickness(8, 4, 0, 4)
    };

    private Button MakeSidebarAction(string label) => new()
    {
        Content = label,
        HorizontalAlignment = HorizontalAlignment.Stretch,
        HorizontalContentAlignment = HorizontalAlignment.Left,
        Background = new SolidColorBrush(Colors.Transparent),
        BorderThickness = new Thickness(0),
        CornerRadius = new CornerRadius(10),
        Padding = new Thickness(12, 7, 12, 7),
        Foreground = TextPrimaryBrush
    };

    private void AddFilterButton(StackPanel parent, SidebarFilterKind kind, string label)
    {
        var row = new Grid();
        var title = new TextBlock { Text = label };
        var count = new TextBlock { Text = "0", HorizontalAlignment = HorizontalAlignment.Right, Opacity = 0.75, FontSize = 11 };
        row.Children.Add(title);
        row.Children.Add(count);

        var btn = new Button
        {
            Content = row,
            HorizontalAlignment = HorizontalAlignment.Stretch,
            HorizontalContentAlignment = HorizontalAlignment.Stretch,
            CornerRadius = new CornerRadius(11),
            Padding = new Thickness(12, 8, 12, 8),
            BorderThickness = new Thickness(0)
        };
        btn.Click += (_, _) =>
        {
            Store.FilterKind = kind;
            UpdateFilterPillStyles();
            Store.RefreshFiltered();
            RenderTorrentList();
        };
        _filterButtons[kind] = (btn, count);
        parent.Children.Add(btn);
    }

    private void RenderTorrentList()
    {
        _emptyStateText.Visibility = Store.Torrents.Count == 0 ? Visibility.Visible : Visibility.Collapsed;
        _torrentListPanel.Children.Clear();

        foreach (var item in Store.Torrents)
        {
            var card = new Border
            {
                Background = CardBrush,
                BorderBrush = BorderSoftBrush,
                BorderThickness = new Thickness(1),
                CornerRadius = new CornerRadius(14),
                Padding = new Thickness(16, 14, 16, 14)
            };
            var stack = new StackPanel { Spacing = 8 };
            var top = new Grid();

            var info = new StackPanel { Spacing = 2, Margin = new Thickness(0, 0, 260, 0) };
            info.Children.Add(new TextBlock
            {
                Text = item.Name,
                FontSize = 14,
                FontWeight = FontWeights.SemiBold,
                Foreground = TextPrimaryBrush,
                TextTrimming = TextTrimming.CharacterEllipsis
            });
            info.Children.Add(new TextBlock
            {
                Text = $"{Formatters.Bytes(item.DownloadedBytes)} of {Formatters.Bytes(item.TotalSize)} · {item.StateLabel} · ↓ {Formatters.Speed(item.DownloadRate)}  ↑ {Formatters.Speed(item.UploadRate)}",
                FontSize = 11.5,
                Foreground = item.State == "downloading" ? ForestBrush : TextSecondaryBrush,
                TextTrimming = TextTrimming.CharacterEllipsis
            });
            top.Children.Add(info);

            var actions = new StackPanel
            {
                Orientation = Orientation.Horizontal,
                Spacing = 6,
                HorizontalAlignment = HorizontalAlignment.Right,
                VerticalAlignment = VerticalAlignment.Center
            };

            if (item.NeedsFileSelection)
            {
                var pickBtn = new Button
                {
                    Content = "Choose files",
                    CornerRadius = new CornerRadius(8),
                    Background = ActivePillBrush,
                    Foreground = ActivePillTextBrush,
                    FontSize = 11.5,
                    FontWeight = FontWeights.SemiBold
                };
                pickBtn.Click += async (_, _) => await ShowFileSelectionDialogAsync(item);
                actions.Children.Add(pickBtn);
            }
            else if (item.State == "paused")
            {
                var resumeBtn = new Button { Content = "Resume", CornerRadius = new CornerRadius(8), Background = HexBrush(0x14, 0xFF, 0xFF, 0xFF), FontSize = 11.5 };
                resumeBtn.Click += (_, _) => Store.Resume(item.Id);
                actions.Children.Add(resumeBtn);
            }
            else
            {
                var pauseBtn = new Button { Content = "Pause", CornerRadius = new CornerRadius(8), Background = HexBrush(0x14, 0xFF, 0xFF, 0xFF), FontSize = 11.5 };
                pauseBtn.Click += (_, _) => Store.Pause(item.Id);
                actions.Children.Add(pauseBtn);
            }

            var detailBtn = new Button { Content = "Details", CornerRadius = new CornerRadius(8), Background = HexBrush(0x14, 0xFF, 0xFF, 0xFF), FontSize = 11.5 };
            detailBtn.Click += (_, _) =>
            {
                _selectedTorrentId = item.Id;
                _detailColumn.Width = new GridLength(320);
                _detailPanel.Visibility = Visibility.Visible;
                UpdateDetailPanel(item.Id);
            };
            actions.Children.Add(detailBtn);
            top.Children.Add(actions);

            stack.Children.Add(top);
            stack.Children.Add(new ProgressBar
            {
                Maximum = 1,
                Value = Math.Clamp(item.Progress, 0, 1),
                Foreground = item.State == "seeding" ? DuskBrush : ForestBrush,
                Background = HexBrush(0x14, 0xFF, 0xFF, 0xFF),
                Height = 4,
                CornerRadius = new CornerRadius(2)
            });

            card.Child = stack;
            _torrentListPanel.Children.Add(card);
        }
    }

    public void HandleIncomingArgument(string arg)
    {
        if (string.IsNullOrWhiteSpace(arg)) return;
        DispatcherQueue.TryEnqueue(async () => await ShowAddDialogAsync(arg));
    }

    private void OnTimerTick(object? sender, object e)
    {
        Store.Tick();
        _downRateText.Text = $"↓ {Formatters.Speed(Store.TotalDownloadRate)}";
        _upRateText.Text = $"↑ {Formatters.Speed(Store.TotalUploadRate)}";
        _activeCountText.Text = $"{Store.ActiveCount} active";
        _engineStatusText.Text = Store.EngineStatusText;
        _engineStatusText.Foreground = Store.IsFailClosedActive ? OrangeBrush : TextMutedBrush;

        foreach (var (kind, pair) in _filterButtons)
            pair.Count.Text = Store.CountFor(kind).ToString();

        RenderTorrentList();

        if (_selectedTorrentId is not null)
            UpdateDetailPanel(_selectedTorrentId);

        if (!_filePickerOpen && Store.PendingFileSelectionTorrentId is { } tid)
        {
            var item = Store.AllTorrents.FirstOrDefault(t => t.Id == tid);
            if (item is not null && item.Files.Count > 0)
                _ = ShowFileSelectionDialogAsync(item);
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
            GroveLog.Write($"SystemBackdrop fallback: {ex.Message}");
        }
        _sidebarGrid.Background = HexBrush(Store.Settings.ClearGlass ? (byte)0x28 : (byte)0x66, 0x15, 0x19, 0x17);
    }

    private void UpdateFilterPillStyles()
    {
        foreach (var (kind, pair) in _filterButtons)
        {
            var active = Store.FilterKind == kind;
            pair.Btn.Background = active ? ActivePillBrush : new SolidColorBrush(Colors.Transparent);
            pair.Btn.Foreground = active ? ActivePillTextBrush : TextPrimaryBrush;
        }
        _headerTitleText.Text = Store.FilterKind.ToString();
    }

    private void OnToggleAltLimitsClick(object sender, RoutedEventArgs e)
    {
        Store.Settings.UseAltSpeedLimits = !Store.Settings.UseAltSpeedLimits;
        Store.SaveSettings();
        _altLimitsBtn.Foreground = Store.Settings.UseAltSpeedLimits ? OrangeBrush : TextPrimaryBrush;
    }

    private void CloseDetails()
    {
        _selectedTorrentId = null;
        _detailColumn.Width = new GridLength(0);
        _detailPanel.Visibility = Visibility.Collapsed;
    }

    private void UpdateDetailPanel(string id)
    {
        var item = Store.AllTorrents.FirstOrDefault(t => t.Id == id);
        if (item is null) return;
        _detailTitle.Text = item.Name;
        _detailStats.Text =
            $"{item.StateLabel} · {Formatters.Percent(item.Progress)}\n" +
            $"↓ {Formatters.Speed(item.DownloadRate)}  ↑ {Formatters.Speed(item.UploadRate)}\n" +
            $"Downloaded: {Formatters.Bytes(item.DownloadedBytes)} / {Formatters.Bytes(item.TotalSize)}\n" +
            $"Seeds: {item.SeedsConnected} ({item.SeedsTotal}) · Peers: {item.PeersConnected} ({item.PeersTotal})\n" +
            $"ETA: {Formatters.Eta(item.EtaSeconds)} · Ratio: {item.Ratio:0.00}\n" +
            $"Save path: {item.SavePath}";

        _detailFilesPanel.Children.Clear();
        foreach (var f in item.Files)
        {
            _detailFilesPanel.Children.Add(new TextBlock
            {
                Text = $"{f.FileName} ({Formatters.Bytes(f.Size)}) — {Formatters.Percent(f.Progress)}",
                FontSize = 11.5,
                Foreground = TextSecondaryBrush,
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
        var errorText = new TextBlock { Foreground = DangerFgBrush, TextWrapping = TextWrapping.Wrap, Visibility = Visibility.Collapsed };

        var panel = new StackPanel { Spacing = 10, Width = 440 };
        panel.Children.Add(MakeSectionHeader("MAGNET, URL, OR .TORRENT FILE", new Thickness(0)));
        panel.Children.Add(sourceBox);
        panel.Children.Add(MakeSectionHeader("SAVE FOLDER", new Thickness(0)));
        panel.Children.Add(saveBox);
        panel.Children.Add(MakeSectionHeader("CATEGORY (OPTIONAL)", new Thickness(0)));
        panel.Children.Add(catBox);
        panel.Children.Add(seqCheck);
        panel.Children.Add(pausedCheck);
        panel.Children.Add(metaCheck);
        panel.Children.Add(new TextBlock { Text = "Magnet file lists appear after adding and fetching metadata.", FontSize = 11.5, Foreground = TextMutedBrush });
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
                RenderTorrentList();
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

            if (await dialog.ShowAsync() == ContentDialogResult.Primary)
                Store.ConfirmMagnetFiles(item.Id, checks.Select(c => c.Box.IsChecked == true ? 4 : 0).ToArray());
            else
                Store.PendingFileSelectionTorrentId = null;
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
        var errText = new TextBlock { Foreground = DangerFgBrush, Visibility = Visibility.Collapsed };

        var panel = new StackPanel { Spacing = 8, Width = 440 };
        panel.Children.Add(MakeSectionHeader("SOURCE FILE OR FOLDER", new Thickness(0)));
        panel.Children.Add(srcBox);
        panel.Children.Add(MakeSectionHeader("OUTPUT .TORRENT PATH", new Thickness(0)));
        panel.Children.Add(outBox);
        panel.Children.Add(MakeSectionHeader("TRACKERS (ONE PER LINE)", new Thickness(0)));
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
        panel.Children.Add(MakeSectionHeader("DEFAULT SAVE FOLDER", new Thickness(0)));
        panel.Children.Add(saveBox);
        panel.Children.Add(MakeSectionHeader("LISTEN PORT", new Thickness(0)));
        panel.Children.Add(portBox);
        panel.Children.Add(MakeSectionHeader("BIND TO NETWORK INTERFACE (Any = fail-closed off)", new Thickness(0)));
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
