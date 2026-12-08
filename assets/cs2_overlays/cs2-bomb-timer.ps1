# CS2 bomb timer overlay
# A small transparent always-on-top window that counts the C4 down after a plant.
# luma listens to CS2's official Game State Integration and sends one command
# per line over a loopback socket (-CommandPort):
#   PLANT <milliseconds left>   start (or correct) the countdown
#   DEFUSED / EXPLODED          show the outcome for a moment
#   CLEAR                       hide the timer
#   PREVIEW                     show a placeholder so the window can be moved
# The game itself is never touched, which keeps it VAC-safe.
# When luma closes the socket, the overlay closes with it.

param(
    [int]$CommandPort = 0,
    [int]$OverlayX = -1,          # -1 = automatic (centered)
    [int]$OverlayY = -1,          # -1 = automatic (below CS2's round timer)
    [double]$FuseSeconds = 40,
    [string]$LabelKit = "Kit only",
    [string]$LabelLate = "Too late",
    [string]$LabelDefused = "Defused",
    [string]$LabelExploded = "Exploded",
    [string]$LabelPreview = "Bomb timer",
    [string]$LabelMove = "Drag to move",
    [string]$Snapshot = "",       # render one frame to a PNG and exit (for checking the look)
    [double]$SnapshotSeconds = 7
)

$ErrorActionPreference = "Stop"
[Console]::OutputEncoding = [System.Text.Encoding]::UTF8
Add-Type -AssemblyName System.Windows.Forms, System.Drawing

Add-Type -TypeDefinition 'using System.Runtime.InteropServices; public static class DpiAware { [DllImport("user32.dll")] public static extern bool SetProcessDPIAware(); }'
[void][DpiAware]::SetProcessDPIAware()
$g = [System.Drawing.Graphics]::FromHwnd([IntPtr]::Zero)
$DpiScale = $g.DpiX / 96
$g.Dispose()

$OverlayCode = @'
using System;
using System.Drawing;
using System.Drawing.Drawing2D;
using System.Drawing.Imaging;
using System.Drawing.Text;
using System.Globalization;
using System.IO;
using System.Net;
using System.Net.Sockets;
using System.Runtime.InteropServices;
using System.Threading;
using System.Windows.Forms;

public class BombOverlay : Form
{
    enum Mode { Idle, Preview, Planted, Result }

    [StructLayout(LayoutKind.Sequential, Pack = 1)]
    struct BLENDFUNCTION { public byte BlendOp; public byte BlendFlags; public byte SourceConstantAlpha; public byte AlphaFormat; }

    [DllImport("user32.dll", SetLastError = true)]
    static extern bool UpdateLayeredWindow(IntPtr hwnd, IntPtr hdcDst, IntPtr pptDst, ref Size psize, IntPtr hdcSrc, ref Point pprSrc, int crKey, ref BLENDFUNCTION pblend, int dwFlags);
    [DllImport("user32.dll")] static extern IntPtr GetDC(IntPtr hWnd);
    [DllImport("user32.dll")] static extern int ReleaseDC(IntPtr hWnd, IntPtr hDC);
    [DllImport("gdi32.dll")] static extern IntPtr CreateCompatibleDC(IntPtr hDC);
    [DllImport("gdi32.dll")] static extern bool DeleteDC(IntPtr hdc);
    [DllImport("gdi32.dll")] static extern IntPtr SelectObject(IntPtr hDC, IntPtr hObject);
    [DllImport("gdi32.dll")] static extern bool DeleteObject(IntPtr hObject);

    public string LabelKit = "Kit only", LabelLate = "Too late", LabelDefused = "Defused",
        LabelExploded = "Exploded", LabelPreview = "Bomb timer", LabelMove = "Drag to move";

    static readonly Color Foreground = Color.FromArgb(248, 246, 239);
    static readonly Color Safe = Color.FromArgb(226, 155, 65);
    static readonly Color Kit = Color.FromArgb(255, 202, 108);
    static readonly Color Late = Color.FromArgb(255, 124, 104);
    static readonly Color Good = Color.FromArgb(148, 200, 236);
    static readonly Color Muted = Color.FromArgb(188, 181, 169);

    const float MinWidth = 164;
    const float PanelHeight = 50;
    const float PaddingX = 11;
    const float Chamfer = 8;
    const float TextGap = 10;

    float width = MinWidth;
    readonly float scale;
    readonly double fuse;
    readonly Font digits, title, detail, outcome;
    float clockWidth;
    Mode mode = Mode.Idle;
    DateTime endsAt, until;
    string resultText;
    Color resultColor;
    System.Windows.Forms.Timer ticker;
    int requestedX, requestedY;

    public BombOverlay(int x, int y, float scale, double fuse)
    {
        this.scale = scale;
        this.fuse = fuse;
        FormBorderStyle = FormBorderStyle.None;
        ShowInTaskbar = false;
        TopMost = true;
        AutoScaleMode = AutoScaleMode.None;
        StartPosition = FormStartPosition.Manual;

        digits = new Font("Bahnschrift", 31, FontStyle.Bold, GraphicsUnit.Pixel);
        title = new Font("Segoe UI", 14, FontStyle.Bold, GraphicsUnit.Pixel);
        detail = new Font("Segoe UI", 11, FontStyle.Bold, GraphicsUnit.Pixel);
        outcome = new Font("Segoe UI", 17, FontStyle.Bold, GraphicsUnit.Pixel);
        requestedX = x;
        requestedY = y;

        ticker = new System.Windows.Forms.Timer();
        ticker.Interval = 100;
        ticker.Tick += delegate { Tick(); };
    }

    /// Widens the window to fit the longest label, then places it. Called once
    /// the labels are set, since translations can run longer than English.
    public void Fit()
    {
        using (Bitmap probe = new Bitmap(1, 1))
        using (Graphics g = Graphics.FromImage(probe))
        {
            g.TextRenderingHint = TextRenderingHint.AntiAliasGridFit;
            int maxMinutes = (int)Math.Ceiling(fuse) / 60;
            string widestTime = new string('8', maxMinutes.ToString(CultureInfo.InvariantCulture).Length) + ":88.8";
            clockWidth = (float)Math.Ceiling(g.MeasureString(widestTime, digits).Width + 2 * PaddingX);
            float labelWidth = Math.Max(g.MeasureString(LabelPreview.ToUpperInvariant(), title).Width,
                g.MeasureString(LabelMove, detail).Width);
            foreach (string label in new string[] { LabelKit, LabelLate })
                labelWidth = Math.Max(labelWidth, g.MeasureString(label.ToUpperInvariant(), detail).Width);
            float outcomeWidth = Math.Max(g.MeasureString(LabelDefused.ToUpperInvariant(), outcome).Width,
                g.MeasureString(LabelExploded.ToUpperInvariant(), outcome).Width);
            width = Math.Max(MinWidth, Math.Max(outcomeWidth + 2 * PaddingX,
                clockWidth + TextGap + labelWidth + PaddingX));
        }
        int pixelWidth = (int)Math.Ceiling(width * scale);
        Rectangle screen = Screen.PrimaryScreen.Bounds;
        int pixelHeight = (int)Math.Ceiling(PanelHeight * scale);
        int autoX = screen.Left + (screen.Width - pixelWidth) / 2;
        int autoY = screen.Top + (int)(screen.Height * 0.11);
        int x = requestedX < 0 ? autoX : requestedX;
        int y = requestedY < 0 ? autoY : requestedY;
        if (!OnAnyScreen(new Rectangle(x, y, pixelWidth, pixelHeight))) { x = autoX; y = autoY; }
        Location = new Point(x, y);
        Size = new Size(pixelWidth, pixelHeight);
    }

    /// A spot remembered on a monitor that is no longer connected would put
    /// the timer where nobody can see or drag it.
    static bool OnAnyScreen(Rectangle window)
    {
        foreach (Screen s in Screen.AllScreens)
        {
            Rectangle overlap = Rectangle.Intersect(s.Bounds, window);
            if (overlap.Width >= window.Width / 2 && overlap.Height >= window.Height / 2) return true;
        }
        return false;
    }

    protected override CreateParams CreateParams
    {
        get
        {
            CreateParams cp = base.CreateParams;
            cp.ExStyle |= 0x80000 | 0x80 | 0x08000000;   // layered, tool window, no-activate
            return cp;
        }
    }

    protected override bool ShowWithoutActivation { get { return true; } }

    protected override void OnShown(EventArgs e)
    {
        base.OnShown(e);
        Render();
        ticker.Start();
        Thread reader = new Thread(ReadCommands);
        reader.IsBackground = true;
        reader.Start();
    }

    // Commands come over a loopback socket luma listens on, not standard input:
    // the PowerShell host reads a redirected stdin itself, so the overlay would
    // never see them. When luma closes the socket (or quits), the overlay closes.
    public int CommandPort;

    void ReadCommands()
    {
        try
        {
            using (TcpClient client = new TcpClient())
            {
                client.Connect(IPAddress.Loopback, CommandPort);
                using (StreamReader input = new StreamReader(client.GetStream()))
                {
                    string line;
                    while ((line = input.ReadLine()) != null)
                    {
                        string command = line;
                        try { BeginInvoke(new Action(delegate { RunCommand(command); })); } catch { }
                    }
                }
            }
        }
        catch { }
        try { BeginInvoke(new Action(Close)); } catch { }
    }

    public void RunCommand(string line)
    {
        string[] parts = line.Trim().Split(' ');
        switch (parts[0].ToUpperInvariant())
        {
            case "PLANT":
                double ms;
                if (parts.Length < 2 || !double.TryParse(parts[1], NumberStyles.Float, CultureInfo.InvariantCulture, out ms)) ms = fuse * 1000;
                mode = Mode.Planted;
                endsAt = DateTime.UtcNow.AddMilliseconds(ms);
                break;
            case "DEFUSED": ShowResult(LabelDefused, Good); break;
            case "EXPLODED": ShowResult(LabelExploded, Late); break;
            case "CLEAR": mode = Mode.Idle; break;
            case "PREVIEW":
                if (mode == Mode.Idle) { mode = Mode.Preview; until = DateTime.UtcNow.AddSeconds(8); }
                break;
        }
        Console.WriteLine("OK " + parts[0].ToUpperInvariant() + " " + mode);
        Render();
    }

    void ShowResult(string text, Color color)
    {
        if (mode == Mode.Idle) return;
        mode = Mode.Result;
        resultText = text;
        resultColor = color;
        until = DateTime.UtcNow.AddSeconds(3);
    }

    void Tick()
    {
        DateTime now = DateTime.UtcNow;
        if (mode == Mode.Planted && now >= endsAt) ShowResult(LabelExploded, Late);
        else if ((mode == Mode.Preview || mode == Mode.Result) && now >= until) mode = Mode.Idle;
        else if (mode == Mode.Idle) return;
        Render();
    }

    protected override void WndProc(ref Message m)
    {
        if (m.Msg == 0x84)   // WM_NCHITTEST: draggable while visible, see-through while hidden
        {
            m.Result = (IntPtr)(mode == Mode.Idle ? -1 : 2);   // HTTRANSPARENT : HTCAPTION
            return;
        }
        if (m.Msg == 0xA5) { Close(); return; }   // right-click closes the overlay
        if (m.Msg == 0x232) Console.WriteLine("POS " + Left + " " + Top);   // WM_EXITSIZEMOVE: luma remembers the spot
        base.WndProc(ref m);
    }

    // One decimal, rounded up to the tenth so it never reads 0.0 early.
    static string FormatTime(double seconds)
    {
        int tenths = (int)Math.Ceiling(seconds * 10 - 1e-9);
        int whole = tenths / 10;
        return string.Format(CultureInfo.InvariantCulture, "{0}:{1:00}.{2}", whole / 60, whole % 60, tenths % 10);
    }

    static void DrawText(Graphics g, string text, Font font, Color color, float x, float centerY)
    {
        using (SolidBrush brush = new SolidBrush(color))
            g.DrawString(text, font, brush, x, centerY - font.GetHeight(g) / 2);
    }

    void DrawPanel(Graphics g, Color accent)
    {
        RectangleF box = new RectangleF(1, 1, width - 2, PanelHeight - 2);
        PointF[] plate = {
            new PointF(box.Left, box.Top), new PointF(box.Right - Chamfer, box.Top),
            new PointF(box.Right, box.Top + Chamfer), new PointF(box.Right, box.Bottom - Chamfer),
            new PointF(box.Right - Chamfer, box.Bottom), new PointF(box.Left, box.Bottom)
        };
        using (LinearGradientBrush background = new LinearGradientBrush(box,
            Color.FromArgb(158, 41, 39, 37), Color.FromArgb(184, 19, 19, 20), LinearGradientMode.Vertical))
        using (Pen edge = new Pen(Color.FromArgb(88, 161, 151, 136)))
        using (SolidBrush rail = new SolidBrush(accent))
        {
            g.FillPolygon(background, plate);
            g.DrawPolygon(edge, plate);
            g.FillRectangle(rail, box.Left, box.Top, 2, box.Height);
        }
    }

    public Bitmap Draw(DateTime now)
    {
        Bitmap bmp = new Bitmap(Width, Height, PixelFormat.Format32bppArgb);
        using (Graphics g = Graphics.FromImage(bmp))
        {
            g.Clear(Color.Transparent);
            if (mode == Mode.Idle) return bmp;
            g.ScaleTransform(scale, scale);
            g.SmoothingMode = SmoothingMode.AntiAlias;
            g.TextRenderingHint = TextRenderingHint.AntiAliasGridFit;

            bool preview = mode == Mode.Preview;
            if (mode == Mode.Result)
            {
                DrawPanel(g, resultColor);
                string result = resultText.ToUpperInvariant();
                float x = (width - g.MeasureString(result, outcome).Width) / 2;
                DrawText(g, result, outcome, resultColor, x, PanelHeight / 2);
                return bmp;
            }

            double left = preview ? fuse : Math.Max(0, (endsAt - now).TotalSeconds);
            Color accent = preview || left >= 10 ? Safe : left >= 5 ? Kit : Late;
            DrawPanel(g, accent);

            const float centerY = 22;
            using (Pen divider = new Pen(Color.FromArgb(86, Muted)))
                g.DrawLine(divider, clockWidth + 3, 8, clockWidth - 3, 36);

            string time = FormatTime(left);
            float timeX = (clockWidth - g.MeasureString(time, digits).Width) / 2;
            Color timeColor = preview ? Muted : left < 5 ? Late : Foreground;
            DrawText(g, time, digits, timeColor, timeX, 26);

            float textX = clockWidth + TextGap;
            if (preview)
            {
                DrawText(g, LabelPreview.ToUpperInvariant(), title, Foreground, textX, 15);
                DrawText(g, LabelMove, detail, Muted, textX, 31);
            }
            else if (left >= 10)
            {
                DrawText(g, "C4", title, accent, textX, centerY);
            }
            else
            {
                DrawText(g, "C4", detail, Muted, textX, 14);
                string hint = left >= 5 ? LabelKit : LabelLate;
                DrawText(g, hint.ToUpperInvariant(), detail, accent, textX, 30);
            }

            float trackWidth = width - 2 * PaddingX;
            const float trackY = 42;
            const float trackHeight = 3;
            using (SolidBrush track = new SolidBrush(Color.FromArgb(48, Foreground)))
                g.FillRectangle(track, PaddingX, trackY, trackWidth, trackHeight);
            using (SolidBrush fill = new SolidBrush(accent))
                g.FillRectangle(fill, PaddingX, trackY, trackWidth * (float)Math.Min(1, left / fuse), trackHeight);
        }
        return bmp;
    }

    public void Snapshot(string path, double secondsLeft)
    {
        DateTime now = DateTime.UtcNow;
        if (secondsLeft < 0) { mode = Mode.Preview; }
        else { mode = Mode.Planted; endsAt = now.AddSeconds(secondsLeft); }
        using (Bitmap bmp = Draw(now)) bmp.Save(path, ImageFormat.Png);
    }

    void Render()
    {
        if (!IsHandleCreated) return;
        using (Bitmap bmp = Draw(DateTime.UtcNow))
        {
            IntPtr screenDc = GetDC(IntPtr.Zero);
            IntPtr memDc = CreateCompatibleDC(screenDc);
            IntPtr hBmp = IntPtr.Zero, old = IntPtr.Zero;
            try
            {
                hBmp = bmp.GetHbitmap(Color.FromArgb(0));
                old = SelectObject(memDc, hBmp);
                Size size = new Size(bmp.Width, bmp.Height);
                Point src = new Point(0, 0);
                BLENDFUNCTION bf = new BLENDFUNCTION();
                bf.BlendOp = 0; bf.BlendFlags = 0; bf.SourceConstantAlpha = 255; bf.AlphaFormat = 1;
                UpdateLayeredWindow(Handle, screenDc, IntPtr.Zero, ref size, memDc, ref src, 0, ref bf, 2);
            }
            finally
            {
                ReleaseDC(IntPtr.Zero, screenDc);
                if (hBmp != IntPtr.Zero) { SelectObject(memDc, old); DeleteObject(hBmp); }
                DeleteDC(memDc);
            }
        }
    }
}
'@

Add-Type -TypeDefinition $OverlayCode -ReferencedAssemblies System.Windows.Forms, System.Drawing
$overlay = New-Object BombOverlay -ArgumentList $OverlayX, $OverlayY, ([single]$DpiScale), ([double][Math]::Max(1, $FuseSeconds))
$overlay.LabelKit = $LabelKit
$overlay.LabelLate = $LabelLate
$overlay.LabelDefused = $LabelDefused
$overlay.LabelExploded = $LabelExploded
$overlay.LabelPreview = $LabelPreview
$overlay.LabelMove = $LabelMove
$overlay.CommandPort = $CommandPort
$overlay.Fit()

if ($Snapshot) {
    $overlay.Snapshot($Snapshot, $SnapshotSeconds)
    Write-Host "Saved $Snapshot"
    return
}

Write-Host "READY"
[System.Windows.Forms.Application]::Run($overlay)
