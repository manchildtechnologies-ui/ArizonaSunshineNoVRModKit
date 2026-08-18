using System.Diagnostics;
using System.Runtime.InteropServices;
using System.Text.Json;
using System.Text.Json.Nodes;
using System.Text.Json.Serialization;
using Microsoft.Win32;

namespace ArizonaSunshineNoVRLauncher;

internal static class Program
{
    [STAThread]
    private static void Main()
    {
        ApplicationConfiguration.Initialize();
        Application.Run(new MainForm());
    }
}

public sealed class BindingProfile
{
    public string Name { get; set; } = "Default";
    public Dictionary<string, string> Bindings { get; set; } = new(StringComparer.OrdinalIgnoreCase)
    {
        ["Move forward"] = "W / Left Stick Up",
        ["Move backward"] = "S / Left Stick Down",
        ["Strafe left"] = "A / Left Stick Left",
        ["Strafe right"] = "D / Left Stick Right",
        ["Look"] = "Mouse / Right Stick",
        ["Interact / pickup"] = "E / Xbox A",
        ["Throw"] = "G / Xbox B",
        ["Swap hands"] = "Q / Xbox X",
        ["Left-hand action"] = "Mouse0 / Xbox RT",
        ["Right-hand action"] = "Mouse1 / Xbox LT",
        ["Alternate action"] = "Left Shift / Xbox LB or RB",
        ["Movement activation"] = "Space",
        ["Turn left / right"] = "C / V"
    };
    public Dictionary<string, bool> Options { get; set; } = new(StringComparer.OrdinalIgnoreCase)
    {
        ["NoVR mode"] = true,
        ["Keep keyboard + controller active"] = true,
        ["Invert right-stick Y"] = true,
        ["Enable rotation"] = true,
        ["Allow strafing"] = true,
        ["Teleport movement"] = false,
        ["Free/sliding movement"] = true,
        ["Movement enabled"] = true,
        ["Hold movement button"] = false,
        ["Show controller hints"] = true,
        ["Show interaction tooltips"] = true,
        ["Show FPS"] = false,
        ["Subtitles"] = false,
        ["Fullscreen"] = true,
        ["HDR"] = false,
        ["High-end CPU effects"] = true,
        ["Sound effects"] = true,
        ["Music"] = true,
        ["Voice chat"] = true
    };
}

public sealed class MainForm : Form
{
    private readonly ComboBox _profileBox = new() { DropDownStyle = ComboBoxStyle.DropDownList };
    private readonly DataGridView _grid = new() { AllowUserToAddRows = false, AutoSizeColumnsMode = DataGridViewAutoSizeColumnsMode.Fill, RowHeadersVisible = false };
    private readonly CheckedListBox _options = new() { CheckOnClick = true, Dock = DockStyle.Fill, BorderStyle = BorderStyle.None };
    private readonly Label _status = new() { AutoSize = true, Text = "Ready" };
    private readonly string _profilePath = Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.LocalApplicationData), "ArizonaSunshineNoVRLauncher", "NoVR_Bindings.json");
    private BindingProfile _profile = new();
    private int _captureRow = -1;
    private readonly System.Windows.Forms.Timer _controllerTimer = new() { Interval = 50 };
    private ushort _lastButtons;
    private byte _lastLeftTrigger;
    private byte _lastRightTrigger;
    private bool _forwardControllerInput;
    private bool _leftMouseHeld;
    private bool _rightMouseHeld;
    private bool _sprintHeld;

    [DllImport("xinput1_4.dll", EntryPoint = "XInputGetState")]
    private static extern uint XInputGetState(uint userIndex, out XInputState state);
    [DllImport("user32.dll")] private static extern void keybd_event(byte virtualKey, byte scanCode, uint flags, UIntPtr extraInfo);
    [DllImport("user32.dll")] private static extern void mouse_event(uint flags, uint dx, uint dy, uint data, UIntPtr extraInfo);
    private const uint KeyUpFlag = 0x0002, MouseLeftDown = 0x0002, MouseLeftUp = 0x0004, MouseRightDown = 0x0008, MouseRightUp = 0x0010;

    [StructLayout(LayoutKind.Sequential)] private struct XInputState { public uint PacketNumber; public XInputGamepad Gamepad; }
    [StructLayout(LayoutKind.Sequential)] private struct XInputGamepad { public ushort Buttons; public byte LeftTrigger; public byte RightTrigger; public short ThumbLX; public short ThumbLY; public short ThumbRX; public short ThumbRY; }
    private const ushort DPadUp = 0x0001, DPadDown = 0x0002, DPadLeft = 0x0004, DPadRight = 0x0008;
    private const ushort Start = 0x0010, Back = 0x0020, LeftThumb = 0x0040, RightThumb = 0x0080;
    private const ushort LeftShoulder = 0x0100, RightShoulder = 0x0200, A = 0x1000, B = 0x2000, X = 0x4000, Y = 0x8000;

    public MainForm()
    {
        Text = "Arizona Sunshine NoVR — Controller Bindings";
        Width = 820;
        Height = 620;
        StartPosition = FormStartPosition.CenterScreen;
        MinimumSize = new Size(720, 480);

        var top = new FlowLayoutPanel { Dock = DockStyle.Top, Height = 58, Padding = new Padding(10), WrapContents = false };
        top.Controls.Add(new Label { Text = "Profile:", AutoSize = true, Padding = new Padding(0, 8, 4, 0) });
        _profileBox.Width = 150;
        _profileBox.Items.Add("Default");
        _profileBox.SelectedIndex = 0;
        top.Controls.Add(_profileBox);
        var save = new Button { Text = "Save profile", AutoSize = true };
        save.Click += (_, _) => SaveProfile();
        top.Controls.Add(save);
        var launch = new Button { Text = "Save && Launch NoVR", AutoSize = true };
        launch.Click += (_, _) => { SaveProfile(); LaunchGame(); };
        top.Controls.Add(launch);

        _grid.Dock = DockStyle.Fill;
        _grid.Columns.Add("action", "Action");
        _grid.Columns.Add("binding", "Binding");
        _grid.CellValueChanged += (_, e) =>
        {
            if (e.RowIndex >= 0 && e.ColumnIndex == 1)
                _profile.Bindings[_grid.Rows[e.RowIndex].Cells[0].Value?.ToString() ?? ""] = _grid.Rows[e.RowIndex].Cells[1].Value?.ToString() ?? "";
        };
        _grid.CellClick += (_, e) =>
        {
            if (e.RowIndex >= 0 && e.ColumnIndex == 1)
            {
                _captureRow = e.RowIndex;
                _status.Text = "Press an Xbox button or trigger...";
            }
        };

        var split = new SplitContainer { Dock = DockStyle.Fill, Orientation = Orientation.Vertical, SplitterDistance = 535 };
        split.Panel1.Controls.Add(_grid);
        var optionPanel = new Panel { Dock = DockStyle.Fill, Padding = new Padding(10) };
        optionPanel.Controls.Add(_options);
        optionPanel.Controls.Add(new Label { Text = "Game options", Dock = DockStyle.Top, Height = 28, Font = new Font(Font, FontStyle.Bold) });
        split.Panel2.Controls.Add(optionPanel);

        var bottom = new Panel { Dock = DockStyle.Bottom, Height = 42, Padding = new Padding(10, 5, 10, 5) };
        bottom.Controls.Add(_status);
        Controls.Add(split);
        Controls.Add(bottom);
        Controls.Add(top);
        _options.ItemCheck += OptionsItemCheck;
        LoadProfile();
        _controllerTimer.Tick += CaptureController;
        _controllerTimer.Start();
    }

    private void LoadProfile()
    {
        try
        {
            if (File.Exists(_profilePath))
                _profile = JsonSerializer.Deserialize<BindingProfile>(File.ReadAllText(_profilePath)) ?? new BindingProfile();
        }
        catch (Exception ex) { _status.Text = "Could not read profile: " + ex.Message; }
        RefreshGrid();
    }

    private void RefreshGrid()
    {
        _grid.Rows.Clear();
        foreach (var pair in _profile.Bindings)
            _grid.Rows.Add(pair.Key, pair.Value);
        _options.Items.Clear();
        foreach (var option in _profile.Options)
            _options.Items.Add(option.Key, option.Value);
    }

    private void OptionsItemCheck(object? sender, ItemCheckEventArgs e)
    {
        if (e.NewValue != CheckState.Checked) return;
        var selected = _options.Items[e.Index]?.ToString();
        var other = selected == "Teleport movement" ? "Free/sliding movement" : selected == "Free/sliding movement" ? "Teleport movement" : null;
        if (other is null) return;
        var index = _options.Items.IndexOf(other);
        if (index >= 0) _options.SetItemCheckState(index, CheckState.Unchecked);
    }

    private void SaveProfile()
    {
        try
        {
            _profile.Name = _profileBox.Text;
            _profile.Options = _options.Items.Cast<string>().ToDictionary(x => x, x => _options.CheckedItems.Contains(x), StringComparer.OrdinalIgnoreCase);
            Directory.CreateDirectory(Path.GetDirectoryName(_profilePath)!);
            var options = new JsonSerializerOptions { WriteIndented = true, DefaultIgnoreCondition = JsonIgnoreCondition.WhenWritingNull };
            File.WriteAllText(_profilePath, JsonSerializer.Serialize(_profile, options));
            _status.Text = "Saved: " + _profilePath;
        }
        catch (Exception ex) { _status.Text = "Could not save profile: " + ex.Message; }
    }

    private void CaptureController(object? sender, EventArgs e)
    {
        if (XInputGetState(0, out var state) != 0) return;
        var pad = state.Gamepad;
        string? pressed = null;
        var rising = (ushort)(pad.Buttons & ~_lastButtons);
        var leftTriggerRising = pad.LeftTrigger > 180 && _lastLeftTrigger <= 180;
        var rightTriggerRising = pad.RightTrigger > 180 && _lastRightTrigger <= 180;
        if (_captureRow >= 0 && _captureRow < _grid.Rows.Count && (rising & A) != 0) pressed = "Xbox A";
        else if (_captureRow >= 0 && _captureRow < _grid.Rows.Count && (rising & B) != 0) pressed = "Xbox B";
        else if (_captureRow >= 0 && _captureRow < _grid.Rows.Count && (rising & X) != 0) pressed = "Xbox X";
        else if (_captureRow >= 0 && _captureRow < _grid.Rows.Count && (rising & Y) != 0) pressed = "Xbox Y";
        else if (_captureRow >= 0 && _captureRow < _grid.Rows.Count && (rising & LeftShoulder) != 0) pressed = "Xbox LB";
        else if (_captureRow >= 0 && _captureRow < _grid.Rows.Count && (rising & RightShoulder) != 0) pressed = "Xbox RB";
        else if (_captureRow >= 0 && _captureRow < _grid.Rows.Count && (rising & Start) != 0) pressed = "Xbox Start";
        else if (_captureRow >= 0 && _captureRow < _grid.Rows.Count && (rising & Back) != 0) pressed = "Xbox Back";
        else if (_captureRow >= 0 && _captureRow < _grid.Rows.Count && (rising & LeftThumb) != 0) pressed = "Xbox L3";
        else if (_captureRow >= 0 && _captureRow < _grid.Rows.Count && (rising & RightThumb) != 0) pressed = "Xbox R3";
        else if (_captureRow >= 0 && _captureRow < _grid.Rows.Count && leftTriggerRising) pressed = "Xbox LT";
        else if (_captureRow >= 0 && _captureRow < _grid.Rows.Count && rightTriggerRising) pressed = "Xbox RT";
        else if (_captureRow >= 0 && _captureRow < _grid.Rows.Count && (rising & DPadUp) != 0) pressed = "Xbox D-pad Up";
        else if (_captureRow >= 0 && _captureRow < _grid.Rows.Count && (rising & DPadDown) != 0) pressed = "Xbox D-pad Down";
        else if (_captureRow >= 0 && _captureRow < _grid.Rows.Count && (rising & DPadLeft) != 0) pressed = "Xbox D-pad Left";
        else if (_captureRow >= 0 && _captureRow < _grid.Rows.Count && (rising & DPadRight) != 0) pressed = "Xbox D-pad Right";
        _lastButtons = pad.Buttons; _lastLeftTrigger = pad.LeftTrigger; _lastRightTrigger = pad.RightTrigger;
        if (_forwardControllerInput && _captureRow < 0) ForwardControllerInput(pad, rising, leftTriggerRising, rightTriggerRising);
        if (pressed is null) return;
        var action = _grid.Rows[_captureRow].Cells[0].Value?.ToString() ?? "";
        _grid.Rows[_captureRow].Cells[1].Value = pressed;
        _profile.Bindings[action] = pressed;
        _status.Text = action + " bound to " + pressed;
        _captureRow = -1;
    }

    private bool BindingHeld(string action, XInputGamepad pad)
    {
        if (!_profile.Bindings.TryGetValue(action, out var value)) return false;
        return value switch
        {
            "Xbox A" => (pad.Buttons & A) != 0, "Xbox B" => (pad.Buttons & B) != 0,
            "Xbox X" => (pad.Buttons & X) != 0, "Xbox Y" => (pad.Buttons & Y) != 0,
            "Xbox LB" => (pad.Buttons & LeftShoulder) != 0, "Xbox RB" => (pad.Buttons & RightShoulder) != 0,
            "Xbox LT" => pad.LeftTrigger > 180, "Xbox RT" => pad.RightTrigger > 180,
            _ => false
        };
    }

    private void TapKey(byte key) { keybd_event(key, 0, 0, UIntPtr.Zero); keybd_event(key, 0, KeyUpFlag, UIntPtr.Zero); }

    private void ForwardControllerInput(XInputGamepad pad, ushort rising, bool leftTriggerRising, bool rightTriggerRising)
    {
        bool RisingFor(string action)
        {
            if (!_profile.Bindings.TryGetValue(action, out var value)) return false;
            return value switch
            {
                "Xbox A" => (rising & A) != 0, "Xbox B" => (rising & B) != 0, "Xbox X" => (rising & X) != 0, "Xbox Y" => (rising & Y) != 0,
                "Xbox LB" => (rising & LeftShoulder) != 0, "Xbox RB" => (rising & RightShoulder) != 0,
                "Xbox LT" => leftTriggerRising, "Xbox RT" => rightTriggerRising, _ => false
            };
        }
        if (RisingFor("Interact / pickup")) TapKey(0x45);
        if (RisingFor("Throw")) TapKey(0x47);
        if (RisingFor("Swap hands")) TapKey(0x51);
        var leftNow = BindingHeld("Left-hand action", pad);
        var rightNow = BindingHeld("Right-hand action", pad);
        var sprintNow = (pad.Buttons & LeftThumb) != 0;
        if (leftNow != _leftMouseHeld) { mouse_event(leftNow ? MouseLeftDown : MouseLeftUp, 0, 0, 0, UIntPtr.Zero); _leftMouseHeld = leftNow; }
        if (rightNow != _rightMouseHeld) { mouse_event(rightNow ? MouseRightDown : MouseRightUp, 0, 0, 0, UIntPtr.Zero); _rightMouseHeld = rightNow; }
        if (sprintNow != _sprintHeld) { keybd_event(0x10, 0, sprintNow ? 0u : KeyUpFlag, UIntPtr.Zero); _sprintHeld = sprintNow; }
    }

    private void LaunchGame()
    {
        try
        {
            ApplyGameOptions();
            var patcher = Path.Combine(AppContext.BaseDirectory, "patch_freemove_only.ps1");
            if (File.Exists(patcher))
            {
                using var patch = Process.Start(new ProcessStartInfo("powershell.exe", $"-ExecutionPolicy Bypass -File \"{patcher}\" -ProfilePath \"{_profilePath}\"") { UseShellExecute = true, Verb = "runas", WorkingDirectory = Path.GetDirectoryName(patcher)! });
                patch?.WaitForExit();
                if (patch is not null && patch.ExitCode != 0) { _status.Text = "Could not apply controller bindings; game was not launched."; return; }
            }
            var steam = Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.ProgramFilesX86), "Steam", "steam.exe");
            if (!File.Exists(steam)) steam = Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.ProgramFiles), "Steam", "steam.exe");
            if (File.Exists(steam))
                Process.Start(new ProcessStartInfo(steam, "-applaunch 342180 -NoVR") { UseShellExecute = true });
            else
                Process.Start(new ProcessStartInfo("steam://run/342180//-NoVR") { UseShellExecute = true });
            _forwardControllerInput = true;
            WindowState = FormWindowState.Minimized;
            _status.Text = "Launching Arizona Sunshine through Steam...";
        }
        catch (Exception ex) { _status.Text = "Could not launch Steam: " + ex.Message; }
    }

    private void ApplyGameOptions()
    {
        using var key = Registry.CurrentUser.OpenSubKey(@"Software\Vertigo Games\ArizonaSunshine", writable: true);
        if (key is null) { _status.Text = "Game options store was not found; using existing settings."; return; }
        const string settingsValue = "Arizona_UserSettings_h3818304174";
        if (key.GetValue(settingsValue) is not byte[] raw) return;
        var json = System.Text.Encoding.UTF8.GetString(raw).TrimEnd('\0');
        var root = JsonNode.Parse(json)?.AsObject();
        if (root is null) return;
        bool Option(string name, bool fallback) => _profile.Options.TryGetValue(name, out var value) ? value : fallback;
        root["ShowFps"] = Option("Show FPS", false);
        root["ShowControllerHints"] = Option("Show controller hints", false);
        root["ShowInteractionTooltips"] = Option("Show interaction tooltips", true);
        root["SubtitlesDisplayMode"] = Option("Subtitles", true);
        root["EnableRotation"] = Option("Enable rotation", true);
        root["LocomotionAllowStrafing"] = Option("Allow strafing", true);
        var teleport = Option("Teleport movement", false);
        var freeMovement = Option("Free/sliding movement", true);
        root["LocomotionType"] = teleport ? 0 : freeMovement ? 1 : 3;
        root["LocomotionActivation"] = Option("Hold movement button", false) ? 0 : 1;
        root["MovementEnabled"] = Option("Movement enabled", true);
        root["EnableHDR"] = Option("HDR", false);
        root["HighEndCPUEffects"] = Option("High-end CPU effects", false);
        var bytes = System.Text.Encoding.UTF8.GetBytes(root.ToJsonString() + "\0");
        key.SetValue(settingsValue, bytes, RegistryValueKind.Binary);
        var fullscreen = Option("Fullscreen", false) ? 1 : 3;
        key.SetValue("Screenmanager Fullscreen mode_h3630240806", fullscreen, RegistryValueKind.DWord);
    }
}
