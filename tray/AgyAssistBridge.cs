using System;
using System.Collections.Generic;
using System.Diagnostics;
using System.Drawing;
using System.Drawing.Drawing2D;
using System.IO;
using System.Net;
using System.Net.NetworkInformation;
using System.Net.Sockets;
using System.Threading.Tasks;
using System.Web.Script.Serialization;
using System.Windows.Forms;
using Microsoft.Win32;

namespace AgyAssistBridge
{
    internal static class Program
    {
        [STAThread]
        private static void Main()
        {
            Application.EnableVisualStyles();
            Application.SetCompatibleTextRenderingDefault(false);
            Application.Run(new TrayAppContext());
        }
    }

    internal sealed class TrayAppContext : ApplicationContext
    {
        private const string RunRegPath = @"Software\Microsoft\Windows\CurrentVersion\Run";
        private const string RunRegName = "AgyAssistBridge";

        private readonly string _bridgeDir;
        private readonly string _serverScript;
        private readonly string _configPath;
        private readonly NotifyIcon _notifyIcon;
        private readonly ToolStripMenuItem _statusItem;
        private readonly ToolStripMenuItem _urlItem;
        private readonly ToolStripMenuItem _startupItem;
        private readonly Timer _healthTimer;
        private readonly JavaScriptSerializer _json = new JavaScriptSerializer();

        private Process _nodeProc;
        private Icon _connectedIcon;
        private Icon _waitingIcon;

        public TrayAppContext()
        {
            _bridgeDir = AppDomain.CurrentDomain.BaseDirectory.TrimEnd(Path.DirectorySeparatorChar);
            _serverScript = Path.Combine(_bridgeDir, "server.mjs");
            string envCfg = Environment.GetEnvironmentVariable("AGY_BRIDGE_CONFIG");
            _configPath = !string.IsNullOrWhiteSpace(envCfg)
                ? envCfg
                : Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.UserProfile), ".agy-assist-bridge.json");

            _connectedIcon = LoadExeIcon() ?? CreateTrayIcon(Color.FromArgb(3, 169, 244));
            _waitingIcon = CreateGrayscaleIcon(_connectedIcon) ?? CreateTrayIcon(Color.FromArgb(110, 118, 129));

            _statusItem = new ToolStripMenuItem("Antigravity: Checking...") { Enabled = false };
            _urlItem = new ToolStripMenuItem("URL: " + GetBridgeUrl()) { Enabled = false };

            var copyUrlItem = new ToolStripMenuItem("Copy Bridge URL", null, (_, __) => CopyUrl());
            var copyTokenItem = new ToolStripMenuItem("Copy Bearer Token", null, (_, __) => CopyToken());
            var copyBothItem = new ToolStripMenuItem("Copy Bridge URL && Token", null, (_, __) => CopyBoth());
            var resetTokenItem = new ToolStripMenuItem("Reset Bearer Token", null, (_, __) => ResetToken());

            _startupItem = new ToolStripMenuItem("Start with Windows", null, (_, __) => ToggleStartup())
            {
                Checked = IsStartupEnabled()
            };

            var quitItem = new ToolStripMenuItem("Quit", null, (_, __) => QuitApp());

            var menu = new ContextMenuStrip();
            menu.Items.AddRange(new ToolStripItem[]
            {
                _statusItem,
                _urlItem,
                new ToolStripSeparator(),
                copyUrlItem,
                copyTokenItem,
                copyBothItem,
                new ToolStripSeparator(),
                resetTokenItem,
                _startupItem,
                new ToolStripSeparator(),
                quitItem
            });

            _notifyIcon = new NotifyIcon
            {
                Icon = _waitingIcon,
                Text = "Antigravity Assist Bridge",
                ContextMenuStrip = menu,
                Visible = true
            };

            if (!File.Exists(_serverScript))
            {
                MessageBox.Show(
                    "Could not find server.mjs in:\n" + _bridgeDir,
                    "Antigravity Assist Bridge",
                    MessageBoxButtons.OK,
                    MessageBoxIcon.Error);
            }
            else
            {
                StartBridgeProcess(null);
            }

            _healthTimer = new Timer { Interval = 10000 };
            _healthTimer.Tick += async (_, __) => await UpdateHealthAsync();
            _healthTimer.Start();

            var initTask = UpdateHealthAsync();
            _notifyIcon.ShowBalloonTip(
                2500,
                "Antigravity Assist Bridge",
                "Running in background. Right-click tray icon to copy URL & Token.",
                ToolTipIcon.Info);
        }

        private void StartBridgeProcess(string extraArgs)
        {
            StopBridgeProcess();
            var psi = new ProcessStartInfo
            {
                FileName = "node",
                Arguments = string.IsNullOrEmpty(extraArgs)
                    ? "\"" + _serverScript + "\""
                    : "\"" + _serverScript + "\" " + extraArgs,
                WorkingDirectory = _bridgeDir,
                UseShellExecute = false,
                CreateNoWindow = true
            };
            try
            {
                _nodeProc = Process.Start(psi);
            }
            catch (Exception ex)
            {
                DialogResult res = MessageBox.Show(
                    "Node.js 18+ is required to run Antigravity Assist Bridge, but 'node' could not be started:\n" +
                    ex.Message +
                    "\n\nOpen https://nodejs.org/en/download to install Node.js now?",
                    "Antigravity Assist Bridge",
                    MessageBoxButtons.YesNo,
                    MessageBoxIcon.Error);
                if (res == DialogResult.Yes)
                {
                    try { Process.Start("https://nodejs.org/en/download"); } catch { }
                }
                Environment.Exit(1);
            }
        }

        private void StopBridgeProcess()
        {
            if (_nodeProc != null && !_nodeProc.HasExited)
            {
                try
                {
                    _nodeProc.Kill();
                    _nodeProc.WaitForExit(2000);
                }
                catch { }
            }
            _nodeProc = null;
        }

        private Dictionary<string, object> ReadConfig()
        {
            if (!File.Exists(_configPath)) return null;
            try
            {
                string raw = File.ReadAllText(_configPath);
                return _json.Deserialize<Dictionary<string, object>>(raw);
            }
            catch
            {
                return null;
            }
        }

        private int GetPort()
        {
            var cfg = ReadConfig();
            if (cfg != null && cfg.ContainsKey("port") && cfg["port"] != null)
            {
                int p;
                if (int.TryParse(cfg["port"].ToString(), out p) && p > 0) return p;
            }
            return 8766;
        }

        private string GetToken()
        {
            var cfg = ReadConfig();
            if (cfg != null && cfg.ContainsKey("token") && cfg["token"] != null)
            {
                return cfg["token"].ToString();
            }
            return null;
        }

        private static string GetLanIp()
        {
            try
            {
                foreach (NetworkInterface ni in NetworkInterface.GetAllNetworkInterfaces())
                {
                    if (ni.OperationalStatus != OperationalStatus.Up) continue;
                    if (ni.NetworkInterfaceType == NetworkInterfaceType.Loopback) continue;
                    foreach (UnicastIPAddressInformation ua in ni.GetIPProperties().UnicastAddresses)
                    {
                        if (ua.Address.AddressFamily == AddressFamily.InterNetwork &&
                            !IPAddress.IsLoopback(ua.Address))
                        {
                            string ip = ua.Address.ToString();
                            if (!ip.StartsWith("169.254.")) return ip;
                        }
                    }
                }
            }
            catch { }
            return "127.0.0.1";
        }

        private string GetBridgeUrl()
        {
            return "http://" + GetLanIp() + ":" + GetPort();
        }

        private void CopyUrl()
        {
            string url = GetBridgeUrl();
            Clipboard.SetText(url);
            _notifyIcon.ShowBalloonTip(2000, "Antigravity Assist Bridge", "Copied Bridge URL: " + url, ToolTipIcon.Info);
        }

        private void CopyToken()
        {
            string token = GetToken();
            if (!string.IsNullOrEmpty(token))
            {
                Clipboard.SetText(token);
                _notifyIcon.ShowBalloonTip(2000, "Antigravity Assist Bridge", "Bearer token copied to clipboard.", ToolTipIcon.Info);
            }
            else
            {
                _notifyIcon.ShowBalloonTip(2500, "Antigravity Assist Bridge", "Token not ready yet. Try again in a moment.", ToolTipIcon.Warning);
            }
        }

        private void CopyBoth()
        {
            string url = GetBridgeUrl();
            string token = GetToken() ?? "(not found)";
            Clipboard.SetText("Bridge URL: " + url + Environment.NewLine + "Bearer Token: " + token);
            _notifyIcon.ShowBalloonTip(2000, "Antigravity Assist Bridge", "Copied Bridge URL & Bearer Token.", ToolTipIcon.Info);
        }

        private void ResetToken()
        {
            DialogResult res = MessageBox.Show(
                "Generate a new Bearer token? You will need to update it in Home Assistant.",
                "Antigravity Assist Bridge",
                MessageBoxButtons.YesNo,
                MessageBoxIcon.Question);
            if (res == DialogResult.Yes)
            {
                StartBridgeProcess("--reset-token");
                _notifyIcon.ShowBalloonTip(2500, "Antigravity Assist Bridge", "New Bearer token generated.", ToolTipIcon.Info);
            }
        }

        private static bool IsStartupEnabled()
        {
            using (RegistryKey key = Registry.CurrentUser.OpenSubKey(RunRegPath, false))
            {
                return key != null && key.GetValue(RunRegName) != null;
            }
        }

        private void ToggleStartup()
        {
            using (RegistryKey key = Registry.CurrentUser.OpenSubKey(RunRegPath, true))
            {
                if (key == null) return;
                if (IsStartupEnabled())
                {
                    key.DeleteValue(RunRegName, false);
                    _startupItem.Checked = false;
                }
                else
                {
                    key.SetValue(RunRegName, "\"" + Application.ExecutablePath + "\"");
                    _startupItem.Checked = true;
                }
            }
        }

        private async Task UpdateHealthAsync()
        {
            int port = GetPort();
            _urlItem.Text = "URL: " + GetBridgeUrl();
            bool connected = false;
            try
            {
                var req = (HttpWebRequest)WebRequest.Create("http://127.0.0.1:" + port + "/health");
                req.Timeout = 2000;
                using (var resp = (HttpWebResponse)await req.GetResponseAsync())
                using (var reader = new StreamReader(resp.GetResponseStream()))
                {
                    string body = await reader.ReadToEndAsync();
                    var data = _json.Deserialize<Dictionary<string, object>>(body);
                    if (data != null && data.ContainsKey("antigravity_running") && data["antigravity_running"] is bool)
                    {
                        connected = (bool)data["antigravity_running"];
                    }
                }
            }
            catch { }

            _statusItem.Text = connected ? "Antigravity: Connected" : "Antigravity: Not running";
            _notifyIcon.Text = connected
                ? "Antigravity Assist Bridge (Connected)"
                : "Antigravity Assist Bridge (Waiting for Antigravity)";
            _notifyIcon.Icon = connected ? _connectedIcon : _waitingIcon;
        }

        private static Icon LoadExeIcon()
        {
            try
            {
                return Icon.ExtractAssociatedIcon(Application.ExecutablePath);
            }
            catch
            {
                return null;
            }
        }

        private static Icon CreateGrayscaleIcon(Icon source)
        {
            if (source == null) return null;
            try
            {
                using (var srcBmp = source.ToBitmap())
                using (var grayBmp = new Bitmap(srcBmp.Width, srcBmp.Height))
                {
                    for (int y = 0; y < srcBmp.Height; y++)
                    {
                        for (int x = 0; x < srcBmp.Width; x++)
                        {
                            Color c = srcBmp.GetPixel(x, y);
                            int lum = (int)(c.R * 0.3 + c.G * 0.59 + c.B * 0.11);
                            grayBmp.SetPixel(x, y, Color.FromArgb(c.A, lum, lum, lum));
                        }
                    }
                    return Icon.FromHandle(grayBmp.GetHicon());
                }
            }
            catch
            {
                return null;
            }
        }

        private static Icon CreateTrayIcon(Color bg)
        {
            using (var bmp = new Bitmap(32, 32))
            using (var g = Graphics.FromImage(bmp))
            using (var brush = new SolidBrush(bg))
            using (var font = new Font("Segoe UI", 14, FontStyle.Bold))
            using (var sf = new StringFormat { Alignment = StringAlignment.Center, LineAlignment = StringAlignment.Center })
            {
                g.SmoothingMode = SmoothingMode.AntiAlias;
                g.Clear(Color.Transparent);
                g.FillEllipse(brush, 2, 2, 28, 28);
                g.DrawString("A", font, Brushes.White, new RectangleF(0, 1, 32, 32), sf);
                return Icon.FromHandle(bmp.GetHicon());
            }
        }

        private void QuitApp()
        {
            _healthTimer.Stop();
            StopBridgeProcess();
            _notifyIcon.Visible = false;
            _notifyIcon.Dispose();
            Application.Exit();
        }
    }
}
