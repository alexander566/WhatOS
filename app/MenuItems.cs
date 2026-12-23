using System;
using System.Collections.Generic;
using System.Diagnostics;
using System.IO;
using System.Linq;
using System.Runtime.InteropServices;
using System.Text;
using System.Text.RegularExpressions;
using Microsoft.Win32;

namespace WhatOS
{
    static class MenuItems
    {
        const string BlockKey = @"SOFTWARE\Microsoft\Windows\CurrentVersion\Shell Extensions\Blocked";
        static readonly (string path, string where)[] Places =
        {
            (@"*", "Files"), (@"AllFilesystemObjects", "Files"), (@"Directory", "Folders"), (@"Folder", "Folders"),
            (@"Directory\Background", "Desktop"), (@"DesktopBackground", "Desktop"), (@"Drive", "Drives")
        };
        static readonly Dictionary<string, (string name, string desc)> Known = new Dictionary<string, (string, string)>(StringComparer.OrdinalIgnoreCase)
        {
            ["{f81e9010-6ea4-11ce-a7ff-00aa003ca9f6}"] = ("Give access to", "Share a folder over the network"),
            ["{596AB062-B4D2-4215-9F74-E9109B0A8153}"] = ("Restore previous versions", "Older copies of a file from backups"),
            ["{3dad6c5d-2167-4cae-9914-f99e41c12cfa}"] = ("Include in library", "Add a folder to a Windows library"),
            ["{7AD84985-87B4-4a16-BE58-8B72A5B390F7}"] = ("Cast to Device", "Play media on a TV or speaker"),
            ["{e2bf9676-5f8f-435c-97eb-11607a5bedf7}"] = ("Share", "Send a file with the Windows share window"),
            ["{09A47860-11B0-4DA5-AFA5-26D86198A780}"] = ("Scan with Microsoft Defender", "Check a file for viruses"),
            ["{9F156763-7844-4DC4-B2B1-901F640F5155}"] = ("Open in Terminal", "Open a command window in this folder"),
            ["{CA6CC9F1-867A-481E-951E-A28C5E4F01EA}"] = ("Edit in Notepad", "Open a file as text"),
        };

        [DllImport("shlwapi.dll", CharSet = CharSet.Unicode)]
        static extern int SHLoadIndirectString(string src, StringBuilder buf, int len, IntPtr r);
        static string Text(string s)
        {
            if (string.IsNullOrEmpty(s) || s[0] != '@') return s;
            var b = new StringBuilder(260);
            return SHLoadIndirectString(s, b, b.Capacity, IntPtr.Zero) == 0 ? b.ToString() : null;
        }
        static string Clean(string s) => s == null ? null : Regex.Replace(s, "&(?!&)", "").Trim();
        static string ExeOf(string cmd) => Program.ExeOf(cmd);

        static bool Blocked(string clsid)
        {
            foreach (var h in new[] { Registry.LocalMachine, Registry.CurrentUser })
                using (var k = h.OpenSubKey(BlockKey)) if (k?.GetValueNames().Contains(clsid, StringComparer.OrdinalIgnoreCase) == true) return true;
            return false;
        }

        public static List<Dictionary<string, object>> List()
        {
            var ext = new Dictionary<string, Dictionary<string, object>>(StringComparer.OrdinalIgnoreCase);
            var verbs = new List<Dictionary<string, object>>();
            void Add(string clsid, string name, string desc, string where, bool win, bool dead)
            {
                if (!ext.TryGetValue(clsid, out var x))
                    ext[clsid] = x = new Dictionary<string, object> { ["id"] = "ext|" + clsid, ["name"] = name, ["desc"] = desc, ["where"] = new List<string>(), ["win"] = win, ["dead"] = dead, ["on"] = !Blocked(clsid) };
                var w = (List<string>)x["where"]; if (!w.Contains(where)) w.Add(where);
            }
            foreach (var (path, where) in Places)
            {
                using (var k = Registry.ClassesRoot.OpenSubKey(path + @"\shellex\ContextMenuHandlers"))
                    foreach (var n in k?.GetSubKeyNames() ?? new string[0])
                        try
                        {
                            string id; using (var h = k.OpenSubKey(n)) id = h?.GetValue("") as string;
                            if (!Guid.TryParse(id, out _)) id = n;
                            if (!Guid.TryParse(id, out var g)) continue;
                            id = g.ToString("B").ToUpperInvariant();
                            if (Known.TryGetValue(id, out var kn)) { Add(id, kn.name, kn.desc, where, true, false); continue; }
                            string dll = null, cn = null;
                            using (var c = Registry.ClassesRoot.OpenSubKey(@"CLSID\" + id)) { cn = c?.GetValue("") as string; using (var s = c?.OpenSubKey("InprocServer32")) dll = s?.GetValue("") as string; }
                            if (dll == null) continue;
                            dll = Environment.ExpandEnvironmentVariables(dll).Trim('"');
                            if (!dll.Contains("\\")) dll = Path.Combine(Environment.SystemDirectory, dll);
                            var dead = !File.Exists(dll);
                            if (dead && dll.StartsWith(Environment.GetFolderPath(Environment.SpecialFolder.Windows), StringComparison.OrdinalIgnoreCase)) continue;
                            var v = dead ? null : FileVersionInfo.GetVersionInfo(dll);
                            if (v?.CompanyName != null && v.CompanyName.StartsWith("Microsoft", StringComparison.OrdinalIgnoreCase) && dll.StartsWith(Environment.GetFolderPath(Environment.SpecialFolder.Windows), StringComparison.OrdinalIgnoreCase)) continue;
                            var nm = new[] { v?.ProductName, v?.FileDescription, Guid.TryParse(n, out _) ? null : n, cn, Path.GetFileNameWithoutExtension(dll) }.First(x => !string.IsNullOrWhiteSpace(x)).Trim();
                            Add(id, nm, dll, where, false, dead);
                        }
                        catch { }
                using (var k = Registry.ClassesRoot.OpenSubKey(path + @"\shell"))
                    foreach (var n in k?.GetSubKeyNames() ?? new string[0])
                        try
                        {
                            if (n.StartsWith("WhatOS", StringComparison.OrdinalIgnoreCase) || n.Equals("cmd", StringComparison.OrdinalIgnoreCase) || n.Equals("Powershell", StringComparison.OrdinalIgnoreCase)) continue;
                            using (var v = k.OpenSubKey(n))
                            {
                                string cmd; using (var c = v.OpenSubKey("command")) cmd = c?.GetValue("") as string;
                                if (cmd == null && v.GetValue("SubCommands") == null && v.GetValue("ExtendedSubCommandsKey") == null) continue;
                                var exe = cmd == null ? null : ExeOf(cmd);
                                if (exe != null && exe.StartsWith(Environment.GetFolderPath(Environment.SpecialFolder.Windows), StringComparison.OrdinalIgnoreCase)) continue;
                                if (exe == null && ((v.GetValue("MUIVerb") as string ?? v.GetValue("") as string ?? "@").StartsWith("@"))) continue;
                                var nm = Clean(Text(v.GetValue("MUIVerb") as string)) ?? Clean(Text(v.GetValue("") as string)); if (string.IsNullOrWhiteSpace(nm)) nm = n;
                                var same = verbs.FirstOrDefault(x => ((string)x["id"]).Split('|')[2].Equals(n, StringComparison.OrdinalIgnoreCase) && (string)x["name"] == nm);
                                if (same != null) { var p = ((string)same["id"]).Split('|'); same["id"] = "verb|" + p[1] + ";" + path + "|" + p[2]; var w = (List<string>)same["where"]; if (!w.Contains(where)) w.Add(where); same["on"] = (bool)same["on"] || v.GetValue("LegacyDisable") == null; continue; }
                                verbs.Add(new Dictionary<string, object> { ["id"] = "verb|" + path + "|" + n, ["name"] = nm, ["desc"] = exe ?? "Submenu", ["where"] = new List<string> { where }, ["win"] = false, ["dead"] = exe != null && Path.IsPathRooted(exe) && !File.Exists(exe), ["on"] = v.GetValue("LegacyDisable") == null });
                            }
                        }
                        catch { }
            }
            using (var k = Registry.LocalMachine.OpenSubKey(@"SOFTWARE\Classes\PackagedCom\Package"))
                foreach (var p in k?.GetSubKeyNames() ?? new string[0])
                    try
                    {
                        string root; using (var r = Registry.ClassesRoot.OpenSubKey(@"Local Settings\Software\Microsoft\Windows\CurrentVersion\AppModel\Repository\Packages\" + p)) root = r?.GetValue("PackageRootFolder") as string;
                        if (root == null) continue;
                        var mf = Path.Combine(root, "AppxManifest.xml"); if (!File.Exists(mf)) continue;
                        var t = File.ReadAllText(mf); if (!t.Contains("fileExplorerContextMenus")) continue;
                        foreach (Match it in Regex.Matches(t, "<\\w+:ItemType\\b[^>]*\\bType=\"([^\"]+)\"[^>]*>(.*?)</\\w+:ItemType>", RegexOptions.Singleline))
                            foreach (Match vb in Regex.Matches(it.Groups[2].Value, "\\bClsid=\"([^\"]+)\""))
                            {
                                if (!Guid.TryParse(vb.Groups[1].Value, out var g)) continue;
                                var id = g.ToString("B").ToUpperInvariant(); var ty = it.Groups[1].Value;
                                var kn = Known.TryGetValue(id, out var kk);
                                var pn = p.Split('_')[0]; var ms = pn.StartsWith("Microsoft.") || pn.StartsWith("MicrosoftWindows.");
                                var dn = Regex.Match(t, "<DisplayName>([^<]+)</DisplayName>").Groups[1].Value; if (dn.Length == 0 || dn.StartsWith("ms-resource")) dn = Regex.Replace(pn.Substring(pn.IndexOf('.') + 1), "(?<=[a-z])(?=[A-Z])", " ");
                                Add(id, kn ? kk.name : dn, kn ? kk.desc : "Added by the app " + dn, ty.StartsWith("Directory\\Background", StringComparison.OrdinalIgnoreCase) ? "Desktop" : ty.StartsWith("Directory", StringComparison.OrdinalIgnoreCase) ? "Folders" : ty.StartsWith("Drive", StringComparison.OrdinalIgnoreCase) ? "Drives" : "Files", ms, false);
                            }
                    }
                    catch { }
            return ext.Values.Concat(verbs).OrderBy(x => (bool)x["win"]).ThenBy(x => (string)x["name"], StringComparer.OrdinalIgnoreCase).ToList();
        }

        public static void Set(string id, bool on)
        {
            var item = List().FirstOrDefault(x => (string)x["id"] == id);
            if (item == null) throw new Exception("This menu item is no longer on this PC.");
            var f = id.Split('|');
            if (f[0] == "ext")
            {
                if (on) foreach (var h in new[] { Registry.LocalMachine, Registry.CurrentUser })
                    using (var k = h.OpenSubKey(BlockKey, true)) { foreach (var n in k?.GetValueNames() ?? new string[0]) if (n.Equals(f[1], StringComparison.OrdinalIgnoreCase)) k.DeleteValue(n); }
                else using (var k = Registry.LocalMachine.CreateSubKey(BlockKey)) k.SetValue(f[1], "WhatOS: " + item["name"]);
                return;
            }
            var hit = false;
            foreach (var h in new[] { Registry.CurrentUser, Registry.LocalMachine })
            foreach (var pt in f[1].Split(';'))
                using (var k = h.OpenSubKey(@"Software\Classes\" + pt + @"\shell\" + f[2], true))
                {
                    if (k == null) continue;
                    hit = true;
                    if (on) k.DeleteValue("LegacyDisable", false); else k.SetValue("LegacyDisable", "WhatOS");
                }
            if (!hit) throw new Exception("Windows did not allow this change.");
        }

        public static void RestartExplorer()
        {
            var s = Process.GetCurrentProcess().SessionId;
            foreach (var p in Process.GetProcessesByName("explorer")) using (p) if (p.SessionId == s) try { p.Kill(); } catch { }
            for (var i = 0; i < 16; i++) { System.Threading.Thread.Sleep(500); if (Process.GetProcessesByName("explorer").Any(p => p.SessionId == s)) return; }
            Process.Start("explorer.exe");
        }
    }
}
