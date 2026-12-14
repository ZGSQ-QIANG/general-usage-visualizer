using System;
using System.Diagnostics;
using System.Globalization;
using System.IO;
using System.Runtime.InteropServices;
using System.Text;
using System.Text.RegularExpressions;
using System.Threading;
using System.Threading.Tasks;
using System.Windows.Automation;

internal static class WindowTracker
{
    [StructLayout(LayoutKind.Sequential)]
    private struct Rect { public int Left, Top, Right, Bottom; }

    private sealed class Target
    {
        public IntPtr Handle;
        public string Cli;
    }

    private sealed class Layout
    {
        public int Width;
        public int Height;
        public int Left;
        public int Right;
        public int TitleEdge;
        public int TitleFree = -1;
        public bool ExistingQuota;
    }

    [DllImport("user32.dll")] private static extern IntPtr GetForegroundWindow();
    [DllImport("user32.dll")] private static extern bool IsIconic(IntPtr window);
    [DllImport("user32.dll")] private static extern bool IsWindowVisible(IntPtr window);
    [DllImport("user32.dll")] private static extern short GetAsyncKeyState(int key);
    [DllImport("user32.dll")] private static extern uint GetDpiForWindow(IntPtr window);
    [DllImport("user32.dll")] private static extern uint GetWindowThreadProcessId(IntPtr window, out uint processId);
    [DllImport("dwmapi.dll")] private static extern int DwmGetWindowAttribute(IntPtr window, int attribute, out Rect rect, int size);
    [DllImport("kernel32.dll", CharSet = CharSet.Unicode)]
    private static extern int GetPackageFamilyName(IntPtr process, ref uint length, StringBuilder name);
    [DllImport("kernel32.dll", CharSet = CharSet.Unicode)]
    private static extern int GetPackagePathByFullName(string name, ref uint length, StringBuilder path);
    [DllImport("kernel32.dll")] private static extern IntPtr OpenProcess(uint access, bool inherit, uint processId);
    [DllImport("kernel32.dll")] private static extern bool CloseHandle(IntPtr process);
    [DllImport("user32.dll")] private static extern bool SetProcessDpiAwarenessContext(IntPtr context);
    [DllImport("user32.dll")] private static extern int SetWindowRgn(IntPtr window, IntPtr region, bool redraw);
    [DllImport("user32.dll")] private static extern bool SetWindowPos(IntPtr window, IntPtr after, int x, int y, int cx, int cy, uint flags);
    [DllImport("gdi32.dll")] private static extern IntPtr CreateRectRgn(int left, int top, int right, int bottom);
    [DllImport("gdi32.dll")] private static extern int CombineRgn(IntPtr destination, IntPtr first, IntPtr second, int mode);
    [DllImport("gdi32.dll")] private static extern bool DeleteObject(IntPtr objectHandle);

    private static void ReadShapes(IntPtr overlay)
    {
        string line;
        while ((line = Console.ReadLine()) != null)
        {
            if (overlay == IntPtr.Zero || line.Length > 1024) continue;
            var region = CreateRectRgn(0, 0, 0, 0);
            if (region == IntPtr.Zero) continue;
            foreach (var area in line.Split(';'))
            {
                var parts = area.Split(',');
                int left, top, right, bottom;
                if (parts.Length != 4 || !int.TryParse(parts[0], out left) || !int.TryParse(parts[1], out top) ||
                    !int.TryParse(parts[2], out right) || !int.TryParse(parts[3], out bottom)) continue;
                var rectangle = CreateRectRgn(left, top, right, bottom);
                if (rectangle == IntPtr.Zero) continue;
                CombineRgn(region, region, rectangle, 2); // RGN_OR
                DeleteObject(rectangle);
            }
            if (SetWindowRgn(overlay, region, true) == 0) DeleteObject(region);
        }
        Environment.Exit(0);
    }

    private static bool IsStoreBinary(string executable)
    {
        string application = Path.GetDirectoryName(executable);
        string package = Path.GetDirectoryName(application);
        string fullName = Path.GetFileName(package);
        if (!string.Equals(Path.GetFileName(application), "app", StringComparison.OrdinalIgnoreCase) ||
            !Regex.IsMatch(fullName ?? "", @"^OpenAI\.(Codex|ChatGPT)_\d+\.\d+\.\d+\.\d+_(x64|arm64|x86)__2p2nqsd0c76g0$", RegexOptions.IgnoreCase)) return false;
        uint length = 0;
        const int insufficientBuffer = 122;
        if (GetPackagePathByFullName(fullName, ref length, null) != insufficientBuffer) return false;
        var registeredPath = new StringBuilder((int)length);
        return GetPackagePathByFullName(fullName, ref length, registeredPath) == 0 &&
            package.Equals(registeredPath.ToString(), StringComparison.OrdinalIgnoreCase) &&
            File.Exists(Path.Combine(application, "resources", "app.asar"));
    }

    private static Target Identify(IntPtr window)
    {
        uint pid;
        if (window == IntPtr.Zero || GetWindowThreadProcessId(window, out pid) == 0) return null;
        try
        {
            using (var process = Process.GetProcessById((int)pid))
            {
                if (!process.ProcessName.Equals("ChatGPT", StringComparison.OrdinalIgnoreCase) &&
                    !process.ProcessName.Equals("Codex", StringComparison.OrdinalIgnoreCase)) return null;
                var handle = OpenProcess(0x1000, false, pid);
                if (handle == IntPtr.Zero) return null;
                string family = null;
                try
                {
                    uint size = 256;
                    var name = new StringBuilder((int)size);
                    if (GetPackageFamilyName(handle, ref size, name) == 0) family = name.ToString();
                }
                finally { CloseHandle(handle); }
                var executable = process.MainModule.FileName;
                // An executable launched directly from WindowsApps can run without package identity.
                if (family != "OpenAI.Codex_2p2nqsd0c76g0" && family != "OpenAI.ChatGPT_2p2nqsd0c76g0" &&
                    !IsStoreBinary(executable)) return null;
                var cli = Path.Combine(Path.GetDirectoryName(executable), "resources", "codex.exe");
                return new Target { Handle = window, Cli = File.Exists(cli) ? cli : null };
            }
        }
        catch (System.ComponentModel.Win32Exception) { return null; }
        catch (ArgumentException) { return null; }
        catch (InvalidOperationException) { return null; }
    }

    private static Layout Inspect(IntPtr handle, Rect frame, double scale)
    {
        int width = frame.Right - frame.Left, height = frame.Bottom - frame.Top;
        var layout = new Layout { Width = width, Height = height, Right = width };
        int sidebar = 0, divider = width, titleRight = 0, controlLeft = width;
        System.Windows.Rect composer = System.Windows.Rect.Empty;
        var walker = TreeWalker.ControlViewWalker;
        var queue = new System.Collections.Generic.Queue<AutomationElement>();
        queue.Enqueue(AutomationElement.FromHandle(handle));
        for (int visited = 0; visited < 500 && queue.Count > 0; visited++)
        {
            var element = queue.Dequeue();
            var info = element.Current;
            if (info.IsOffscreen) continue;
            var type = info.ControlType;
            if (type == ControlType.Text || type == ControlType.Image || type == ControlType.ListItem || type == ControlType.MenuItem) continue;
            var box = info.BoundingRectangle;
            double x = box.Left - frame.Left, y = box.Top - frame.Top;
            if ((type == ControlType.Edit || type == ControlType.ComboBox) && box.Width >= 180 * scale &&
                y > height / 2 && box.Bottom <= frame.Bottom + 4 && (composer.IsEmpty || box.Bottom > composer.Bottom))
                composer = box;
            if ((type == ControlType.Thumb || type == ControlType.Separator || type == ControlType.Slider) &&
                box.Width > 0 && box.Width < 44 * scale && y < 105 * scale && box.Height >= 120 * scale)
            {
                int edge = (int)Math.Round(x + box.Width / 2);
                if (edge >= 140 * scale && edge <= 380 * scale && edge < width * 0.42) sidebar = Math.Max(sidebar, edge);
                if (edge >= 420 * scale && edge <= width - 180 * scale) divider = Math.Min(divider, edge);
            }
            if (type == ControlType.Button && y >= -2 && y < 45 * scale && box.Width > 30 * scale && info.Name == "查看剩余额度")
                layout.ExistingQuota = true;
            if ((type == ControlType.Button || type == ControlType.Header || type == ControlType.TabItem) &&
                y >= -2 * scale && y <= 32 * scale && box.Height > 0 && box.Height <= 49 * scale && x >= 0)
            {
                int end = (int)Math.Ceiling(x + box.Width);
                if (x + box.Width / 2 < width / 2) titleRight = Math.Max(titleRight, end);
                else controlLeft = Math.Min(controlLeft, (int)Math.Floor(x));
            }
            if (type == ControlType.Edit || type == ControlType.Button || type == ControlType.Hyperlink || queue.Count > 500) continue;
            for (var child = walker.GetFirstChild(element); child != null && queue.Count < 600; child = walker.GetNextSibling(child))
                queue.Enqueue(child);
        }
        if (!composer.IsEmpty)
        {
            double center = composer.Left + composer.Width / 2 - frame.Left;
            if (divider <= center) divider = width;
            if (sidebar >= center) sidebar = 0;
            if (sidebar == 0 && divider == width && center > width / 2 + 65 * scale && center < width * 0.78)
                sidebar = (int)Math.Round(2 * center - width);
            else if (sidebar == 0 && divider == width && center < width / 2 - 65 * scale && center > width * 0.23)
                divider = (int)Math.Round(2 * center);
        }
        layout.Left = sidebar;
        layout.Right = divider;
        if (titleRight > sidebar) layout.TitleEdge = titleRight - sidebar;
        if (layout.TitleEdge > 0 || controlLeft < divider)
        {
            int mid = (sidebar + divider) / 2;
            layout.TitleFree = Math.Max(0, Math.Min(mid - Math.Max(sidebar, titleRight), Math.Min(divider, controlLeft) - mid));
        }
        return layout;
    }

    private static string Quote(string value)
    {
        return value == null ? "null" : "\"" + value.Replace("\\", "\\\\").Replace("\"", "\\\"") + "\"";
    }

    private static void Main(string[] arguments)
    {
        SetProcessDpiAwarenessContext(new IntPtr(-4)); // Per-monitor DPI awareness V2
        Console.OutputEncoding = new UTF8Encoding(false);
        long overlayValue;
        var overlay = arguments.Length == 1 && long.TryParse(arguments[0], out overlayValue) ? new IntPtr(overlayValue) : IntPtr.Zero;
        var watchParent = new Thread(() => ReadShapes(overlay));
        watchParent.IsBackground = true;
        watchParent.Start();
        IntPtr active = IntPtr.Zero, inspected = IntPtr.Zero;
        Target target = null;
        Layout layout = null;
        Task<Layout> pending = null;
        long nextScan = 0;
        var clock = Stopwatch.StartNew();
        long nextRaise = 0;
        string last = null;
        while (true)
        {
            var window = GetForegroundWindow();
            if (window == overlay && target != null) window = active;
            if (window != active)
            {
                active = window;
                target = Identify(window);
                layout = null;
                nextScan = 0;
            }
            if (pending != null && pending.IsCompleted)
            {
                if (inspected == active && pending.Status == TaskStatus.RanToCompletion) layout = pending.Result;
                pending = null;
            }
            var down = (GetAsyncKeyState(1) < 0 ? 1 : 0) | (GetAsyncKeyState(2) < 0 ? 2 : 0) | (GetAsyncKeyState(4) < 0 ? 4 : 0);
            string data = "null";
            Rect box;
            if (target != null && IsWindowVisible(active) && !IsIconic(active) &&
                DwmGetWindowAttribute(active, 9, out box, Marshal.SizeOf(typeof(Rect))) == 0)
            {
                if (overlay != IntPtr.Zero && IsWindowVisible(overlay) && clock.ElapsedMilliseconds >= nextRaise)
                {
                    // Electron can drop TOPMOST when showing a non-activating transparent window.
                    // Raise only while its Codex window is in use. Leave keyboard focus in Codex.
                    SetWindowPos(overlay, new IntPtr(-1), 0, 0, 0, 0, 0x0013); // NOSIZE | NOMOVE | NOACTIVATE
                    nextRaise = clock.ElapsedMilliseconds + 250;
                }
                int width = box.Right - box.Left, height = box.Bottom - box.Top;
                if (pending == null && clock.ElapsedMilliseconds >= nextScan)
                {
                    nextScan = clock.ElapsedMilliseconds + 650;
                    inspected = active;
                    var candidate = active;
                    var dpi = GetDpiForWindow(active);
                    double scale = (dpi == 0 ? 96u : dpi) / 96.0;
                    pending = Task.Factory.StartNew(() => {
                        try { return Inspect(candidate, box, scale); }
                        catch (ElementNotAvailableException) { return null; }
                        catch (COMException) { return null; }
                        catch (InvalidOperationException) { return null; }
                    });
                }
                bool valid = layout != null && layout.Width == width && layout.Height == height;
                data = String.Format(CultureInfo.InvariantCulture,
                    "{{\"id\":\"{0}\",\"x\":{1},\"y\":{2},\"width\":{3},\"height\":{4},\"left\":{5},\"right\":{6},\"existingQuota\":{7},\"cli\":{8},\"titleEdge\":{9},\"titleFree\":{10}}}",
                    active, box.Left, box.Top, width, height, valid ? layout.Left : 0, valid ? layout.Right : width,
                    valid && layout.ExistingQuota ? "true" : "false", Quote(target.Cli),
                    valid ? layout.TitleEdge : 0, valid ? layout.TitleFree : -1);
            }
            var message = "{\"window\":" + data + ",\"buttons\":" + down.ToString(CultureInfo.InvariantCulture) + "}";
            if (message != last) { Console.WriteLine(message); last = message; }
            Thread.Sleep(16);
        }
    }
}
