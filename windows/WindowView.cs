using System;
using System.Collections.Generic;
using System.Diagnostics;
using System.Drawing;
using System.Drawing.Imaging;
using System.IO;
using System.Net;
using System.Net.Sockets;
using System.Net.NetworkInformation;
using System.Linq;
using System.Runtime.InteropServices;
using System.Security.Cryptography;
using System.Text;
using System.Threading;
using FORMATETC=System.Runtime.InteropServices.ComTypes.FORMATETC;
using STGMEDIUM=System.Runtime.InteropServices.ComTypes.STGMEDIUM;
using DVASPECT=System.Runtime.InteropServices.ComTypes.DVASPECT;
using TYMED=System.Runtime.InteropServices.ComTypes.TYMED;
using System.Text.RegularExpressions;
using System.Web.Script.Serialization;
using System.Windows.Forms;

namespace Parallex {
    internal static class Native {
        [StructLayout(LayoutKind.Sequential)] public struct Rect { public int left, top, right, bottom; }
        [StructLayout(LayoutKind.Sequential)] public struct Pt { public int x, y; }
        [StructLayout(LayoutKind.Sequential)] public struct GuiThreadInfo {
            public uint size, flags;
            public IntPtr active, focus, capture, menuOwner, moveSize, caret;
            public Rect caretRect;
        }
        [StructLayout(LayoutKind.Sequential)] struct ComboInfo {
            public uint size;
            public Rect itemRect, buttonRect;
            public uint buttonState;
            public IntPtr combo, edit, list;
        }
        [StructLayout(LayoutKind.Sequential)] struct MenuBarInfo {
            public uint size;
            public Rect rect;
            public IntPtr menu, menuWindow;
            public uint flags;
        }
        public delegate bool WindowIterator(IntPtr w, IntPtr state);
        [DllImport("user32")] public static extern bool EnumWindows(WindowIterator iter, IntPtr state);
        [DllImport("user32")] public static extern bool IsWindowVisible(IntPtr w);
        [DllImport("user32")] public static extern bool IsWindow(IntPtr w);
        [DllImport("user32")] public static extern bool IsIconic(IntPtr w);
        [DllImport("user32")] public static extern bool IsZoomed(IntPtr w);
        [DllImport("user32")] public static extern bool IsWindowEnabled(IntPtr w);
        [DllImport("user32")] public static extern bool IsHungAppWindow(IntPtr w);
        [DllImport("user32")] public static extern uint GetDpiForWindow(IntPtr w);
        [DllImport("user32")] public static extern IntPtr SetThreadDpiAwarenessContext(IntPtr context);
        [DllImport("user32")] public static extern bool SetWindowPos(IntPtr w,IntPtr after,int x,int y,int width,int height,uint flags);
        [DllImport("user32",CharSet=CharSet.Unicode)] private static extern int GetWindowText(IntPtr w, StringBuilder text, int size);
        [DllImport("user32",CharSet=CharSet.Unicode)] private static extern int GetClassName(IntPtr w, StringBuilder text, int size);
        [DllImport("user32")] public static extern uint GetWindowThreadProcessId(IntPtr w, out uint pid);
        [DllImport("user32")] public static extern IntPtr GetAncestor(IntPtr w, uint flags);
        [DllImport("user32")] public static extern IntPtr GetWindow(IntPtr w, uint flags);
        [DllImport("user32")] static extern IntPtr GetParent(IntPtr w);
        [DllImport("user32")] public static extern IntPtr GetLastActivePopup(IntPtr w);
        [DllImport("user32")] static extern bool GetComboBoxInfo(IntPtr w, ref ComboInfo info);
        [DllImport("user32")] static extern bool GetMenuBarInfo(IntPtr w,int obj,int item,ref MenuBarInfo info);
        [DllImport("user32")] static extern bool GetGUIThreadInfo(uint thread, ref GuiThreadInfo info);
        [DllImport("user32",EntryPoint="GetWindowLongW")] static extern uint GetWindowStyle(IntPtr w,int index);
        [DllImport("user32")] public static extern bool GetWindowRect(IntPtr w, out Rect rect);
        [DllImport("user32")] public static extern bool PrintWindow(IntPtr w, IntPtr dc, uint flags);
        [DllImport("user32")] public static extern bool SetProcessDPIAware();
        [DllImport("user32")] public static extern IntPtr GetForegroundWindow();
        [DllImport("user32")] public static extern bool SetForegroundWindow(IntPtr w);
        [DllImport("kernel32")] public static extern uint GetCurrentThreadId();
        [DllImport("user32")] public static extern bool AttachThreadInput(uint from,uint to,bool attach);
        [DllImport("user32")] public static extern bool ShowWindowAsync(IntPtr w, int mode);
        [DllImport("user32")] public static extern bool SetCursorPos(int x,int y);
        [DllImport("user32")] public static extern bool ClientToScreen(IntPtr w,ref Pt point);
        [DllImport("user32")] public static extern IntPtr WindowFromPoint(Pt p);
        [DllImport("user32")] static extern short GetAsyncKeyState(int vk);
        [DllImport("user32")] static extern int GetSystemMetrics(int index);
        [DllImport("user32")] public static extern uint GetClipboardSequenceNumber();
        [DllImport("user32")] public static extern IntPtr GetClipboardOwner();
        [DllImport("user32")] public static extern int CountClipboardFormats();
        [StructLayout(LayoutKind.Sequential)] struct LastInput { public uint Size,Time; }
        [DllImport("user32")] static extern bool GetLastInputInfo(ref LastInput info);
        public static uint? LastInputTime() {
            var info=new LastInput { Size=(uint)Marshal.SizeOf(typeof(LastInput)) };
            return GetLastInputInfo(ref info) ? (uint?)info.Time : null;
        }
        [DllImport("user32")] public static extern IntPtr OpenInputDesktop(uint flags,bool inherit,uint access);
        [DllImport("user32",CharSet=CharSet.Unicode)] public static extern bool GetUserObjectInformation(IntPtr obj,int index,StringBuilder text,int size,out int used);
        [DllImport("user32")] public static extern bool CloseDesktop(IntPtr desk);

        public static string Title(IntPtr w) { var text=new StringBuilder(2048); GetWindowText(w,text,text.Capacity); return text.ToString(); }
        public static string Class(IntPtr w) { var text=new StringBuilder(256); GetClassName(w,text,text.Capacity); return text.ToString(); }
        public static uint Pid(IntPtr w) { uint pid; GetWindowThreadProcessId(w,out pid); return pid; }
        public static IntPtr Root(IntPtr w) { return w==IntPtr.Zero ? w : GetAncestor(w,2); }
        public static IntPtr Owner(IntPtr w) { return Root(GetWindow(w,4)); } // GW_OWNER may be a child control.
        public static bool IsTransient(IntPtr w) {
            uint style=GetWindowStyle(w,-16);
            const uint wsPopup=0x80000000, wsCaption=0x00c00000;
            if((style&wsPopup)==0 || (style&wsCaption)==wsCaption) return false;
            string cls=Class(w);
            if(cls=="#32770" || cls=="tooltips_class32") return false;
            const uint toolOrNoActivate=0x80|0x08000000;
            return (GetWindowStyle(w,-20)&toolOrNoActivate)!=0 || cls=="#32768" || cls=="ComboLBox";
        }
        public static GuiThreadInfo Gui(IntPtr fg) {
            uint pid;
            uint thread=GetWindowThreadProcessId(fg,out pid);
            var info=new GuiThreadInfo { size=(uint)Marshal.SizeOf(typeof(GuiThreadInfo)) };
            if(thread==0 || !GetGUIThreadInfo(thread,ref info) || info.active!=fg) return new GuiThreadInfo();
            return info;
        }
        public static bool SameThread(IntPtr one,IntPtr two) {
            uint a,b;
            return one!=IntPtr.Zero && two!=IntPtr.Zero &&
                GetWindowThreadProcessId(one,out a)==GetWindowThreadProcessId(two,out b) && a!=0 && a==b;
        }
        public static IntPtr ComboList(IntPtr focus) {
            for(var w=focus;w!=IntPtr.Zero;w=GetParent(w)) {
                if(String.Equals(Class(w),"ComboBox",StringComparison.OrdinalIgnoreCase)) {
                    var info=new ComboInfo { size=(uint)Marshal.SizeOf(typeof(ComboInfo)) };
                    if(GetComboBoxInfo(w,ref info)) return Root(info.list);
                }
                if(w==Root(w)) break;
            }
            return IntPtr.Zero;
        }
        public static bool NativeMenu(IntPtr w) {
            if(Class(w)!="#32768") return false;
            var info=new MenuBarInfo { size=(uint)Marshal.SizeOf(typeof(MenuBarInfo)) };
            return GetMenuBarInfo(w,-4,0,ref info) && info.menu!=IntPtr.Zero; // OBJID_CLIENT
        }
        public static Rectangle Bounds(IntPtr w) {
            Rect r; if (!GetWindowRect(w,out r)) return Rectangle.Empty;
            return Rectangle.FromLTRB(r.left,r.top,r.right,r.bottom);
        }
        public static bool HasDesktop() {
            IntPtr d=OpenInputDesktop(0,false,1); if (d==IntPtr.Zero) return false;
            try {
                var name=new StringBuilder(256); int used;
                return GetUserObjectInformation(d,2,name,512,out used) && String.Equals(name.ToString(),"Default",StringComparison.OrdinalIgnoreCase);
            } finally { CloseDesktop(d); }
        }
        public static List<IntPtr> Visible() {
            var windows=new List<IntPtr>();
            EnumWindows(delegate(IntPtr w, IntPtr state) {
                if(IsWindowVisible(w)) windows.Add(w);
                return true;
            },IntPtr.Zero);
            return windows;
        }

        [StructLayout(LayoutKind.Sequential)] struct KeyInput { public ushort vk, scan; public uint flags, time; public UIntPtr extra; }
        [StructLayout(LayoutKind.Sequential)] struct MouseInput { public int x,y; public uint data, flags,time; public UIntPtr extra; }
        [StructLayout(LayoutKind.Explicit)] struct EventData {
            [FieldOffset(0)] public KeyInput key;
            [FieldOffset(0)] public MouseInput mouse;
        }
        [StructLayout(LayoutKind.Sequential)] struct Input { public uint type; public EventData data; }
        [DllImport("user32",SetLastError=true)] static extern uint SendInput(uint count,Input[] events,int size);
        static void Send(Input[] inputs) {
            if (SendInput((uint)inputs.Length,inputs,Marshal.SizeOf(typeof(Input))) != inputs.Length)
                throw new IOException("Input was blocked by Windows.");
        }
        static Input KeyEvent(int vk,bool down) {
            var k=new Input(); k.type=1; k.data.key.vk=(ushort)vk; k.data.key.flags=down?0u:2u;
            if((vk>=33 && vk<=46) || vk==163 || vk==165) k.data.key.flags|=1;
            return k;
        }
        public static void Key(int vk,bool down) { Send(new[]{KeyEvent(vk,down)}); }
        public static void CloseDocument(bool hwp) {
            int key=hwp?115:87; // Hancom Ctrl+F4, Word Ctrl+W. Close one document.
            bool ctrlDown=(GetAsyncKeyState(17)&0x8000)!=0;
            if(ctrlDown) Send(new[]{KeyEvent(key,true),KeyEvent(key,false)});
            else {
                var events=new[]{KeyEvent(17,true),KeyEvent(key,true),KeyEvent(key,false),KeyEvent(17,false)};
                uint sent=SendInput(4,events,Marshal.SizeOf(typeof(Input)));
                if(sent==4) return;
                if(sent==2) Key(key,false);
                if(sent>0) Key(17,false);
                throw new IOException("Windows did not accept the close shortcut.");
            }
        }
        public static void Text(string s) {
            for (int pos=0;pos<s.Length;pos+=256) {
                int count=Math.Min(256,s.Length-pos);
                var input=new Input[count*2];
                for (int i=0;i<count;i++) {
                    var k=new Input(); k.type=1; k.data.key.scan=s[pos+i]; k.data.key.flags=4;
                    input[i*2]=k; k.data.key.flags=6; input[i*2+1]=k;
                }
                Send(input);
            }
        }
        public static void Mouse(uint flags,int delta) {
            var m=new Input(); m.data.mouse.flags=flags; m.data.mouse.data=unchecked((uint)delta); Send(new[]{m});
        }
        public static void ZoomWheel(int delta) {
            var wheel=new Input(); wheel.data.mouse.flags=0x0800; wheel.data.mouse.data=unchecked((uint)delta);
            if((GetAsyncKeyState(17)&0x8000)!=0) { Send(new[]{wheel}); return; }
            var events=new[]{KeyEvent(17,true),wheel,KeyEvent(17,false)};
            uint sent=SendInput(3,events,Marshal.SizeOf(typeof(Input)));
            if(sent==3) return;
            if(sent>0) Key(17,false);
            throw new IOException("Windows did not accept the zoom gesture.");
        }
        public static void ShiftPointer(Pt screen,uint buttonFlags) {
            // Put the move itself in the input queue with Shift, including drag moves.
            // Use the center of the requested physical pixel on the virtual desktop.
            int width=GetSystemMetrics(78), height=GetSystemMetrics(79);
            if(width<=0 || height<=0) throw new IOException("No Windows pointer surface.");
            var m=new Input();
            m.data.mouse.x=(int)(((screen.x-GetSystemMetrics(76))*2L+1)*32768/width);
            m.data.mouse.y=(int)(((screen.y-GetSystemMetrics(77))*2L+1)*32768/height);
            m.data.mouse.flags=0x8000|0x4000|0x2000|1|buttonFlags; // absolute, virtual desktop, uncoalesced move
            if((GetAsyncKeyState(16)&0x8000)!=0) { Send(new[]{m}); return; }
            var up=KeyEvent(160,false); // VK_LSHIFT
            var inputs=new[]{KeyEvent(160,true),m,up};
            uint sent=SendInput(3,inputs,Marshal.SizeOf(typeof(Input)));
            if(sent==3) return;
            // Balance only events this call injected if Windows accepted a prefix.
            if(sent>0) Send(new[]{up});
            if(sent==2 && buttonFlags==2) Mouse(4,0);
            throw new IOException("Shift selection input was blocked by Windows.");
        }
    }

    public class ViewRequest { public string session, title, family, folderHint, editSession, parentSession; public bool launchBlank; }
    public class ExcelOpenReceipt { public string name; public int relay; public int[] existing; }
    internal enum ExcelOpenAction { Wait, Stop, Retry }
    internal sealed class ExcelOpenObservation {
        DateTime firstIdle;
        public ExcelOpenAction Observe(DateTime now,DateTime submitted,bool relayRunning,bool busy,bool documentSeen) {
            if(documentSeen || busy || now<submitted || now-submitted>TimeSpan.FromSeconds(55)) return ExcelOpenAction.Stop;
            if(relayRunning) { firstIdle=DateTime.MinValue; return ExcelOpenAction.Wait; }
            if(firstIdle==DateTime.MinValue) firstIdle=now;
            return now-firstIdle>=TimeSpan.FromSeconds(16) ? ExcelOpenAction.Retry : ExcelOpenAction.Wait;
        }
    }
    public class DocumentBinding { public long handle,processStart; public uint pid; public string name; }
    public class Viewport { public string session; public int width,height,scale100; public bool lossless; }
    public class InputBatch { public long inputSeq; public string window,closeDocument,workingName; public ViewEvent[] events; public Viewport viewport; }
    public class ViewEvent { public string type,action,button,text,clip,origin,copySession; public int x,y,delta,vk; public bool down,shift,directClip; }

    internal static class ExcelTable {
        static readonly Regex tags=new Regex(@"<!--[\s\S]*?-->|<(?:""[^""]*""|'[^']*'|[^<>""'])*>|[^<]+|<");
        static readonly Regex element=new Regex(@"^<\s*(/?)\s*([a-zA-Z][\w:-]*)");
        static readonly Regex attributes=new Regex(@"\s+([\w:-]+)\s*=\s*(?:""([^""]*)""|'([^']*)'|([^\s'""<>]+))");
        static readonly Regex cssBlocks=new Regex(@"<style\b[^>]*>([\s\S]*?)</style\s*>",RegexOptions.IgnoreCase);
        static readonly Regex cssRules=new Regex(@"\.(xl\d+|font\d+)\s*\{([^{}]*)\}",RegexOptions.IgnoreCase);
        static readonly HashSet<string> allowed=new HashSet<string>("table thead tbody tfoot tr td th br p div span font b strong i em u s sub sup".Split(' '));
        // Only literal formatting values cross the bridge. Links, resource URLs,
        // workbook-specific properties and styles of unselected cells stay out.
        static readonly Regex declaration=new Regex(
            @"^(?:font-weight\s*:\s*(?:bold|normal|[1-9]00)|font-style\s*:\s*(?:italic|normal|oblique)|"+
            @"(?:color|background-color)\s*:\s*(?:#[a-f0-9]{3}|#[a-f0-9]{6}|[a-z]{3,20})|"+
            @"font-size\s*:\s*\d{1,3}(?:\.\d+)?(?:pt|px)|text-align\s*:\s*(?:left|center|right|justify)|"+
            @"vertical-align\s*:\s*(?:top|middle|bottom)|text-decoration\s*:\s*(?:underline|line-through|none))$",
            RegexOptions.IgnoreCase);
        static string SafeStyle(string style) {
            return String.Join(";",style.Split(';').Select(x=>x.Trim()).Where(x=>declaration.IsMatch(x)).ToArray());
        }
        static Dictionary<string,string> CellStyles(string source) {
            var styles=new Dictionary<string,string>(StringComparer.OrdinalIgnoreCase);
            int head=source.IndexOf("<head",StringComparison.OrdinalIgnoreCase);
            int end=head<0 ? -1 : source.IndexOf("</head>",head,StringComparison.OrdinalIgnoreCase);
            if(end<0) return styles;
            foreach(Match block in cssBlocks.Matches(source.Substring(head,end-head)))
                foreach(Match rule in cssRules.Matches(block.Groups[1].Value)) {
                    string style=SafeStyle(rule.Groups[2].Value);
                    if(style.Length>0) styles[rule.Groups[1].Value]=style;
                }
            return styles;
        }
        internal static byte[] Format(string source,byte[] fragment,int limit) {
            var styles=CellStyles(source);
            var output=new StringBuilder();
            bool table=false,row=false,cell=false;
            string skip=null;
            foreach(Match token in tags.Matches(Encoding.UTF8.GetString(fragment))) {
                string value=token.Value;
                if(!value.StartsWith("<",StringComparison.Ordinal)) {
                    if(skip==null) output.Append(value);
                } else {
                    Match tag=element.Match(value);
                    if(!tag.Success) continue;
                    string name=tag.Groups[2].Value.ToLowerInvariant();
                    bool closing=tag.Groups[1].Length>0;
                    if(skip!=null) { if(closing && name==skip) skip=null; continue; }
                    if(name=="script" || name=="style" || name=="head") { if(!closing) skip=name; continue; }
                    if(!allowed.Contains(name)) continue;
                    if(name=="table") table=true;
                    if(name=="tr") row=true;
                    if(name=="td" || name=="th") cell=true;
                    // Retain nested rich-text runs without exporting an arbitrary
                    // font face, class, attribute, URL or event from the HTML.
                    output.Append('<');
                    if(closing) output.Append('/');
                    output.Append(name=="font" ? "span" : name);
                    if(!closing) {
                        var style=new List<string>(); string inline=null;
                        foreach(Match attr in attributes.Matches(value)) {
                            string key=attr.Groups[1].Value.ToLowerInvariant();
                            string val=attr.Groups[2].Success?attr.Groups[2].Value:attr.Groups[3].Success?attr.Groups[3].Value:attr.Groups[4].Value;
                            if(key=="class") foreach(string cls in val.Split((char[])null,StringSplitOptions.RemoveEmptyEntries)) {
                                string format; if(styles.TryGetValue(cls,out format)) style.Add(format);
                            }
                            if(key=="style") inline=SafeStyle(val);
                            int span;
                            if((key=="rowspan" || key=="colspan") && (name=="th" || name=="td") &&
                               Int32.TryParse(val,out span) && span>=1 && span<=16384)
                                output.Append(' ').Append(key).Append("=\"").Append(span).Append('"');
                        }
                        if(!String.IsNullOrEmpty(inline)) style.Add(inline);
                        if(style.Count>0) output.Append(" style=\"").Append(String.Join(";",style.ToArray())).Append('"');
                    }
                    output.Append('>');
                }
                if(output.Length>limit) return null;
            }
            // Excel's StartFragment can point inside its surrounding table.
            if(!table) {
                if(!cell) { output.Insert(0,"<td>"); output.Append("</td>"); }
                if(!row) { output.Insert(0,"<tr>"); output.Append("</tr>"); }
                output.Insert(0,"<table>"); output.Append("</table>");
            }
            string result=output.ToString();
            return Encoding.UTF8.GetByteCount(result)<=limit ? Encoding.UTF8.GetBytes(result) : null;
        }
    }

    // PXC1, format byte, two big-endian sizes, UTF-8 plain text, native representation.
    // A negotiated clipboard response carries this binary packet directly. File
    // transfers use the same bytes at a UUID-based path inside the view session.
    internal sealed class OfficeClipboard {
        const int Limit=24*1024*1024;
        const int Plain=0, Rtf=1, Html=2, Png=3;
        static readonly UTF8Encoding Utf8=new UTF8Encoding(false,true);
        readonly int format; readonly string text; readonly byte[] data;
        OfficeClipboard(int kind,string fallback,byte[] native) { format=kind; text=fallback; data=native; }

        internal static string Location(string dir,string direction,string id) {
            Guid parsed;
            return Guid.TryParseExact(id,"D",out parsed) ? Path.Combine(dir,"clip-"+direction+"-"+id+".bin") : null;
        }
        static int UInt(byte[] bytes,int at) {
            return (bytes[at]<<24)|(bytes[at+1]<<16)|(bytes[at+2]<<8)|bytes[at+3];
        }
        static void WriteUInt(byte[] bytes,int offset,int n) {
            bytes[offset]=(byte)(n>>24); bytes[offset+1]=(byte)(n>>16);
            bytes[offset+2]=(byte)(n>>8); bytes[offset+3]=(byte)n;
        }
        static bool ValidPNG(byte[] bytes) {
            if(bytes.Length<33 || bytes.Length>Limit || UInt(bytes,0)!=unchecked((int)0x89504e47) ||
               UInt(bytes,4)!=0x0d0a1a0a || UInt(bytes,8)!=13 || UInt(bytes,12)!=0x49484452) return false;
            int w=UInt(bytes,16),h=UInt(bytes,20);
            return w>0 && h>0 && w<=16384 && h<=16384 && (long)w*h<=24000000;
        }
        internal static OfficeClipboard Read(string path) {
            if(path==null || (File.GetAttributes(path)&FileAttributes.ReparsePoint)!=0) return null;
            using(var stream=File.OpenRead(path)) using(var reader=new BinaryReader(stream)) {
                if(stream.Length<13 || stream.Length>Limit+13) return null;
                byte[] h=reader.ReadBytes(13);
                if(h.Length!=13 || UInt(h,0)!=0x50584331 || h[4]>Png) return null;
                int t=UInt(h,5),d=UInt(h,9);
                if(t<0 || d<0 || (long)t+d+13!=stream.Length || (h[4]==Plain ? (d!=0 || t==0) : d==0)) return null;
                string plain=Utf8.GetString(reader.ReadBytes(t)); byte[] bytes=reader.ReadBytes(d);
                if(bytes.Length!=d || (h[4]==Png && !ValidPNG(bytes))) return null;
                return new OfficeClipboard(h[4],plain,bytes);
            }
        }
        internal byte[] Packet() {
            string plain=text??"";
            int textSize=Utf8.GetByteCount(plain);
            if((long)textSize+data.Length>Limit) throw new InvalidDataException("Clipboard item too large.");
            var bytes=new byte[13+textSize+data.Length];
            bytes[0]=80; bytes[1]=88; bytes[2]=67; bytes[3]=49; bytes[4]=(byte)format;
            WriteUInt(bytes,5,textSize); WriteUInt(bytes,9,data.Length);
            Utf8.GetBytes(plain,0,plain.Length,bytes,13);
            Buffer.BlockCopy(data,0,bytes,13+textSize,data.Length);
            return bytes;
        }
        internal static void WritePacket(string path,byte[] bytes) {
            string tmp=path+"."+Guid.NewGuid().ToString("N")+".tmp";
            try {
                using(var stream=new FileStream(tmp,FileMode.CreateNew,FileAccess.Write,FileShare.None))
                    stream.Write(bytes,0,bytes.Length);
                File.Move(tmp,path);
            } finally { if(File.Exists(tmp)) File.Delete(tmp); }
        }
        static string WindowsHTML(byte[] fragment) {
            const string pattern="Version:1.0\r\nStartHTML:{0:D10}\r\nEndHTML:{1:D10}\r\nStartFragment:{2:D10}\r\nEndFragment:{3:D10}\r\n";
            const string prefix="<html><body><!--StartFragment-->", suffix="<!--EndFragment--></body></html>";
            int start=String.Format(pattern,0,0,0,0).Length,from=start+prefix.Length,to=from+fragment.Length;
            return String.Format(pattern,start,to+suffix.Length,from,to)+prefix+Utf8.GetString(fragment)+suffix;
        }
        static byte[] HTMLFragment(string html) {
            var bytes=Utf8.GetBytes(html);
            var offsets=System.Text.RegularExpressions.Regex.Match(html,@"(?im)^StartFragment:\s*(\d+)\s*$[\s\S]*?^EndFragment:\s*(\d+)\s*$");
            int start,end;
            if(offsets.Success && Int32.TryParse(offsets.Groups[1].Value,out start) &&
               Int32.TryParse(offsets.Groups[2].Value,out end) && start>=0 && end>start && end<=bytes.Length)
                return new ArraySegment<byte>(bytes,start,end-start).ToArray();
            int from=html.IndexOf("<!--StartFragment-->",StringComparison.OrdinalIgnoreCase);
            int to=html.IndexOf("<!--EndFragment-->",StringComparison.OrdinalIgnoreCase);
            return from>=0 && to>from+20 ? Utf8.GetBytes(html.Substring(from+20,to-from-20)) : null;
        }
        internal bool Install(bool requirePNG) {
            if(requirePNG && format!=Png) return false;
            var obj=new DataObject();
            if(!String.IsNullOrEmpty(text)) obj.SetText(text,TextDataFormat.UnicodeText);
            if(format==Png) {
                using(var stream=new MemoryStream(data)) using(var image=Image.FromStream(stream))
                using(var bitmap=new Bitmap(image)) {
                    obj.SetImage(bitmap); obj.SetData("PNG",false,new MemoryStream(data));
                    Clipboard.SetDataObject(obj,true,6,25);
                }
            } else {
                if(format==Rtf) obj.SetData(DataFormats.Rtf,false,new MemoryStream(data));
                if(format==Html) obj.SetText(WindowsHTML(data),TextDataFormat.Html);
                Clipboard.SetDataObject(obj,true,6,25);
            }
            return true;
        }
        static byte[] NativeBytes(object value,Encoding encoding) {
            var str=value as string;
            if(str!=null) return str.Length<=Limit && encoding.GetByteCount(str)<=Limit ? encoding.GetBytes(str) : null;
            var raw=value as byte[];
            if(raw!=null) return raw.Length<=Limit ? raw : null;
            var ms=value as MemoryStream;
            return ms!=null && ms.Length<=Limit ? ms.ToArray() : null;
        }
        [DllImport("kernel32.dll")] static extern UIntPtr GlobalSize(IntPtr memory);
        [DllImport("kernel32.dll")] static extern IntPtr GlobalLock(IntPtr memory);
        [DllImport("kernel32.dll")] static extern bool GlobalUnlock(IntPtr memory);
        [DllImport("ole32.dll")] static extern void ReleaseStgMedium(ref STGMEDIUM medium);

        // CF_HTML offsets refer to the original UTF-8 bytes. WinForms' string
        // conversion can decode them through the Windows ANSI code page first.
        static byte[] NativeHTML(IDataObject obj) {
            var ole=obj as System.Runtime.InteropServices.ComTypes.IDataObject;
            if(ole==null) return null;
            var format=new FORMATETC { cfFormat=unchecked((short)DataFormats.GetFormat(DataFormats.Html).Id),
                dwAspect=DVASPECT.DVASPECT_CONTENT,lindex=-1,tymed=TYMED.TYMED_HGLOBAL };
            if(ole.QueryGetData(ref format)!=0) return null;
            STGMEDIUM medium;
            ole.GetData(ref format,out medium);
            try {
                if(medium.tymed!=TYMED.TYMED_HGLOBAL || medium.unionmember==IntPtr.Zero) return null;
                ulong size=GlobalSize(medium.unionmember).ToUInt64();
                if(size==0 || size>(ulong)Limit) return null;
                IntPtr bytes=GlobalLock(medium.unionmember);
                if(bytes==IntPtr.Zero) return null;
                try {
                    var copy=new byte[(int)size]; Marshal.Copy(bytes,copy,0,copy.Length);
                    return copy;
                } finally { GlobalUnlock(medium.unionmember); }
            } finally { ReleaseStgMedium(ref medium); }
        }
        static byte[] ClipboardHTML(IDataObject obj,bool excel=false) {
            byte[] html=NativeHTML(obj) ?? NativeBytes(obj.GetData(DataFormats.Html,false),Encoding.UTF8);
            if(html==null) return null;
            int terminator=Array.IndexOf(html,(byte)0);
            string source=Utf8.GetString(html,0,terminator<0 ? html.Length : terminator);
            byte[] fragment=HTMLFragment(source);
            return excel && fragment!=null ? ExcelTable.Format(source,fragment,Limit) : fragment;
        }
        internal static OfficeClipboard Capture(IDataObject obj) {
            if(obj==null) return null;
            string plain=obj.GetData(DataFormats.UnicodeText) as string;
            if(plain!=null && plain.Length>Limit) return null;
            // Some HWP selections offer RTF and an object marker or line ending
            // alongside the image. Publishing those as text hides the picture in Mac apps.
            bool textSelection=plain!=null && plain.Any(c=>!Char.IsWhiteSpace(c) && !Char.IsControl(c) && c!='\uFFFC');
            // Excel copies a cell range as a native workbook fragment and a bitmap
            // of its appearance. Export the table, including blank selected cells.
            bool cells=obj.GetDataPresent("Biff12",false) || obj.GetDataPresent("Biff8",false);
            if(cells) {
                byte[] table=ClipboardHTML(obj,true);
                if(table!=null && table.Length>0) return new OfficeClipboard(Html,plain,table);
            }
            if(textSelection || cells) {
                byte[] rich=NativeBytes(obj.GetData(DataFormats.Rtf,false),Encoding.Default);
                if(rich!=null && rich.Length>0) return new OfficeClipboard(Rtf,plain,rich);
                if(!cells) {
                    byte[] fragment=ClipboardHTML(obj);
                    if(fragment!=null && fragment.Length>0) return new OfficeClipboard(Html,plain,fragment);
                }
                if(cells && !String.IsNullOrEmpty(plain)) return new OfficeClipboard(Plain,plain,new byte[0]);
            }
            byte[] png=NativeBytes(obj.GetData("PNG",false),Encoding.UTF8);
            if(png!=null && ValidPNG(png)) return new OfficeClipboard(Png,textSelection ? plain : null,png);
            using(var image=obj.GetData(DataFormats.Bitmap) as Image) {
                if(image!=null && image.Width<=16384 && image.Height<=16384 && (long)image.Width*image.Height<=24000000) {
                    using(var stream=new MemoryStream()) {
                        image.Save(stream,ImageFormat.Png);
                        if(stream.Length<=Limit) return new OfficeClipboard(Png,textSelection ? plain : null,stream.ToArray());
                    }
                }
            }
            if(!textSelection) {
                byte[] rich=NativeBytes(obj.GetData(DataFormats.Rtf,false),Encoding.Default);
                if(rich!=null && rich.Length>0) return new OfficeClipboard(Rtf,plain,rich);
            }
            if(!cells && !textSelection) {
                byte[] fragment=ClipboardHTML(obj);
                if(fragment!=null && fragment.Length>0) return new OfficeClipboard(Html,plain,fragment);
            }
            return String.IsNullOrEmpty(plain) ? null : new OfficeClipboard(Plain,plain,new byte[0]);
        }
    }

    public class DirectEndpoint { public string host, secret; public int port; }
    public class AuthReply { public string type, nonce, proof; }

    // One authenticated, ordered connection per document. The capture worker is STA
    // (Office clipboard); the reader only decodes packets and wakes that worker.
    internal sealed class WindowLink : IDisposable {
        readonly TcpClient client;
        readonly NetworkStream stream;
        readonly JavaScriptSerializer writer = new JavaScriptSerializer();
        readonly Queue<InputBatch> pending = new Queue<InputBatch>();
        readonly AutoResetEvent wake;
        volatile bool closed;
        public bool Open { get { return !closed; } }

        WindowLink(TcpClient c, AutoResetEvent signal) {
            client=c; stream=c.GetStream(); wake=signal;
        }

        static bool ValidGateway(string host, out IPAddress gateway) {
            if(!IPAddress.TryParse(host,out gateway) || gateway.AddressFamily!=AddressFamily.InterNetwork) return false;
            byte[] b=gateway.GetAddressBytes();
            if(!(b[0]==10 || (b[0]==192 && b[1]==168) || (b[0]==172 && b[1]>=16 && b[1]<=31))) return false;
            IPAddress expected=gateway;
            return NetworkInterface.GetAllNetworkInterfaces().Any(n=>n.OperationalStatus==OperationalStatus.Up &&
                n.GetIPProperties().GatewayAddresses.Any(g=>expected.Equals(g.Address)));
        }
        static byte[] RandomBytes(int count) {
            byte[] bytes=new byte[count]; using(var random=RandomNumberGenerator.Create()) random.GetBytes(bytes); return bytes;
        }
        static string Hex(byte[] data) { return BitConverter.ToString(data).Replace("-","").ToLowerInvariant(); }
        static byte[] Unhex(string s) {
            if(String.IsNullOrEmpty(s) || (s.Length%2)!=0) throw new InvalidDataException();
            byte[] bytes=new byte[s.Length/2];
            for(int i=0;i<bytes.Length;i++) bytes[i]=Convert.ToByte(s.Substring(i*2,2),16);
            return bytes;
        }
        static string Proof(byte[] secret,string role,string session,string guest,string host) {
            using(var h=new HMACSHA256(secret)) return Hex(h.ComputeHash(Encoding.UTF8.GetBytes(role+":"+session+":"+guest+":"+host)));
        }
        static bool EqualProof(string a,string b) {
            if(a==null || b==null || a.Length!=b.Length) return false;
            int diff=0; for(int i=0;i<a.Length;i++) diff|=a[i]^b[i]; return diff==0;
        }

        public static WindowLink Connect(DirectEndpoint ep,string session,AutoResetEvent wake) {
            IPAddress address;
            if(ep==null || ep.port<1024 || ep.port>65535 || ep.secret==null || ep.secret.Length!=64 || !ValidGateway(ep.host,out address)) return null;
            var c=new TcpClient(AddressFamily.InterNetwork);
            try {
                c.NoDelay=true; c.SendTimeout=250; c.ReceiveTimeout=1500;
                IAsyncResult ar=c.BeginConnect(address,ep.port,null,null);
                using(var wait=ar.AsyncWaitHandle) {
                    if(!wait.WaitOne(650)) throw new IOException("Window connection timed out.");
                    c.EndConnect(ar);
                }
                var link=new WindowLink(c,wake);
                byte[] secret=Unhex(ep.secret);
                string nonce=Hex(RandomBytes(16));
                link.Write(new {type="hello",session=session,nonce=nonce},null);
                var auth=link.writer.Deserialize<AuthReply>(link.ReadJson());
                if(auth==null || auth.type!="auth" || auth.nonce==null || auth.nonce.Length!=32 ||
                    !EqualProof(auth.proof,Proof(secret,"host",session,nonce,auth.nonce))) throw new InvalidDataException("Invalid window authentication.");
                link.Write(new {type="ready",proof=Proof(secret,"guest",session,nonce,auth.nonce)},null);
                c.ReceiveTimeout=0;
                var reader=new Thread(link.ReadLoop); reader.IsBackground=true; reader.Start();
                return link;
            } catch { c.Close(); throw; }
        }
        static byte[] Count(int n) { return BitConverter.GetBytes(IPAddress.HostToNetworkOrder(n)); }
        void ReadAll(byte[] buffer) {
            int offset=0;
            while(offset<buffer.Length) {
                int n=stream.Read(buffer,offset,buffer.Length-offset); if(n==0) throw new EndOfStreamException();
                offset+=n;
            }
        }
        int ReadCount() { var bytes=new byte[4]; ReadAll(bytes); return IPAddress.NetworkToHostOrder(BitConverter.ToInt32(bytes,0)); }
        string ReadJson() {
            int size=ReadCount(); if(size<2 || size>2097152) throw new InvalidDataException();
            var data=new byte[size]; ReadAll(data);
            if(ReadCount()!=0) throw new InvalidDataException("Unexpected image on input channel.");
            return Encoding.UTF8.GetString(data);
        }
        public void Write(object meta,byte[] payload) {
            byte[] json=Encoding.UTF8.GetBytes(writer.Serialize(meta));
            WriteMessage(stream,json,payload);
        }
        internal static void WriteMessage(Stream output,byte[] json,byte[] payload) {
            int length=payload==null?0:payload.Length;
            var header=new byte[8+json.Length];
            Buffer.BlockCopy(Count(json.Length),0,header,0,4);
            Buffer.BlockCopy(json,0,header,4,json.Length);
            Buffer.BlockCopy(Count(length),0,header,4+json.Length,4);
            output.Write(header,0,header.Length);
            // Time out a stalled socket, while allowing large transfers to make progress.
            const int chunk=256*1024;
            for(int offset=0;offset<length;offset+=chunk) output.Write(payload,offset,Math.Min(chunk,length-offset));
        }
        public bool TryWriteClipboard(object meta,byte[] payload) {
            try { Write(meta,payload); return true; }
            catch(IOException) { }
            catch(SocketException) { }
            catch(ObjectDisposedException) { }
            Dispose(); return false;
        }
        void ReadLoop() {
            var decoder=new JavaScriptSerializer();
            try {
                while(!closed) {
                    var batch=decoder.Deserialize<InputBatch>(ReadJson());
                    if(batch==null || batch.inputSeq<=0) throw new InvalidDataException();
                    lock(pending) {
                        if(pending.Count>=256) throw new IOException("Window event queue is full.");
                        pending.Enqueue(batch);
                    }
                    wake.Set();
                }
            } catch(Exception) { /* EOF or malformed peer: release the socket and resume shared-folder delivery. */ }
            finally { Dispose(); }
        }
        public InputBatch[] Drain() { lock(pending) { var result=pending.ToArray(); pending.Clear(); return result; } }
        public void Dispose() {
            closed=true; client.Close();
            try { wake.Set(); } catch(ObjectDisposedException) {}
        }
    }

    internal sealed class FrameLayout {
        public readonly string Token;
        public readonly List<IntPtr> Layers;
        public readonly Dictionary<IntPtr,Rectangle> Rectangles;
        public readonly Rectangle Region;

        public FrameLayout(string token,List<IntPtr> layers,Dictionary<IntPtr,Rectangle> rectangles,Rectangle region) {
            Token=token; Layers=layers; Rectangles=rectangles; Region=region;
        }
        IntPtr At(int x,int y) {
            for(int i=Layers.Count-1;i>=0;i--)
                if(Rectangles[Layers[i]].Contains(x,y)) return Layers[i];
            return IntPtr.Zero;
        }
        public bool TryPointerTarget(FrameLayout current,int x,int y,out Native.Pt screen,out IntPtr target) {
            screen=new Native.Pt(); target=IntPtr.Zero;
            if(Layers[0]!=current.Layers[0] || x<0 || y<0 || x>=Region.Width || y>=Region.Height) return false;
            screen.x=Region.X+x; screen.y=Region.Y+y;
            target=At(screen.x,screen.y);
            // A tooltip elsewhere may have changed the frame origin or layer list.
            // The actual pixel must still belong to the same, unmoved top surface.
            return target!=IntPtr.Zero && current.At(screen.x,screen.y)==target &&
                Rectangles[target]==current.Rectangles[target];
        }
    }

    // A new document has no path yet. The property is owned by the
    // Windows window manager and disappears with the HWND, even if that handle
    // is later recycled within the same application process.
    internal sealed class DocumentWindowBinding {
        public string parent,session,name,family;
        public uint pid;
        public long handle;
        static readonly IntPtr marker=new IntPtr(1);
        [DllImport("user32",CharSet=CharSet.Unicode)] static extern bool SetProp(IntPtr w,string key,IntPtr value);
        [DllImport("user32",CharSet=CharSet.Unicode)] static extern IntPtr GetProp(IntPtr w,string key);
        const string prefix="Parallex.HwpDocument.";
        const string boundProperty="Parallex.BoundDocument";
        internal static readonly object CreationLock=new object();
        static readonly System.Text.RegularExpressions.Regex blank=new System.Text.RegularExpressions.Regex(
            @"^((?:빈\s*문서|새\s*문서|Untitled|Document)\s*\d+)\s*\*?\s*[-–—]\s*(?:한글|Hangul|Hangeul|Hancom Word)$",
            System.Text.RegularExpressions.RegexOptions.IgnoreCase);
        static readonly System.Text.RegularExpressions.Regex fileCaption=new System.Text.RegularExpressions.Regex(
            @"^([^\\/:*?""<>|\x00-\x1f]+?\.hwpx?)\s*\*?\s*\[((?:[a-z]:\\|\\\\).*?)\]\s*[-–—]\s*.+$",
            System.Text.RegularExpressions.RegexOptions.IgnoreCase);
        static readonly Dictionary<string,string> officeApps=new Dictionary<string,string> {
            {"word","Word"},{"excel","Excel"},{"powerpoint","PowerPoint"}
        };
        static readonly Dictionary<string,System.Text.RegularExpressions.Regex> officeBlanks=
            new Dictionary<string,System.Text.RegularExpressions.Regex> {
                {"word",BlankTitle(@"Document|문서")},
                {"excel",BlankTitle(@"Book|Workbook|통합\s*문서")},
                {"powerpoint",BlankTitle(@"Presentation|프레젠테이션")}
            };
        static System.Text.RegularExpressions.Regex BlankTitle(string labels) {
            return new System.Text.RegularExpressions.Regex(@"^(?:"+labels+@")\s*\d+$",
                System.Text.RegularExpressions.RegexOptions.IgnoreCase);
        }
        internal static bool EmptyOfficeShell(string caption,string family) {
            string app;
            return officeApps.TryGetValue(family,out app) &&
                (String.Equals(caption.Trim(),app,StringComparison.OrdinalIgnoreCase) ||
                 String.Equals(caption.Trim(),"Microsoft "+app,StringComparison.OrdinalIgnoreCase));
        }
        internal static string Name(string caption,bool allowFile,string family="hwp") {
            if(family=="hwp") {
                var match=blank.Match(caption.Trim());
                if(!match.Success && allowFile) match=fileCaption.Match(caption.Trim());
                return match.Success?match.Groups[1].Value:null;
            }
            string app;
            if(!officeApps.TryGetValue(family,out app)) return null;
            var title=System.Text.RegularExpressions.Regex.Match(caption.Trim(),
                @"^(.+?)\s+[-–—]\s+(?:Microsoft\s+)?"+app+@"$",
                System.Text.RegularExpressions.RegexOptions.IgnoreCase);
            if(!title.Success) return null;
            string name=title.Groups[1].Value.Trim();
            if(name.Length==0 || name.Length>255 || name.IndexOfAny(Path.GetInvalidFileNameChars())>=0) return null;
            return allowFile || officeBlanks[family].IsMatch(name) ? name : null;
        }
        [DllImport("mpr.dll",CharSet=CharSet.Unicode)] static extern int WNetGetConnection(string device,StringBuilder remote,ref int length);
        internal static string ExpandDrive(string path) {
            if(path.Length<3 || path[1]!=':' || path[2]!='\\') return path;
            int size=512; var remote=new StringBuilder(size);
            int result=WNetGetConnection(path.Substring(0,2),remote,ref size);
            if(result==234 && size>512 && size<=32768) {
                remote=new StringBuilder(size); result=WNetGetConnection(path.Substring(0,2),remote,ref size);
            }
            return result==0 ? remote.ToString().TrimEnd('\\')+path.Substring(2) : path;
        }
        internal static string SharedPath(string caption,string share,Func<string,string> expandDrive) {
            var m=fileCaption.Match(caption.Trim());
            if(!m.Success) return null;
            string folder=m.Groups[2].Value,name=m.Groups[1].Value;
            return name==Path.GetFileName(name) ? RelativeSharedFile(folder.TrimEnd('\\')+"\\"+name,share,expandDrive) : null;
        }
        internal static string RelativeSharedFile(string path,string share,Func<string,string> expandDrive) {
            if(String.IsNullOrEmpty(path) || path.Length>32768) return null;
            // Office also exposes files on UTM's mapped WebDAV drive as loopback HTTP URLs.
            const string localDav="http://localhost:9843/";
            if(path.StartsWith(localDav,StringComparison.OrdinalIgnoreCase)) {
                if(path.IndexOfAny(new[]{'?', '#', '\\'})>=0) return null;
                var parts=path.Substring(localDav.Length).Split('/').Select(Uri.UnescapeDataString).ToArray();
                if(parts.Any(part=>part.Length==0 || part=="." || part==".." || part.IndexOfAny(Path.GetInvalidFileNameChars())>=0)) return null;
                path=@"\\localhost@9843\DavWWWRoot\"+String.Join("\\",parts);
            }
            if(path.IndexOf('/')>=0 || path.StartsWith(@"\\?\",StringComparison.Ordinal) ||
               path.StartsWith(@"\\.\",StringComparison.Ordinal) || path.Split('\\').Any(segment=>segment==".." || segment==".")) return null;
            if(!path.StartsWith(@"\\",StringComparison.Ordinal) && !(path.Length>3 && path[1]==':' && path[2]=='\\')) return null;
            try {
                string root=Path.GetFullPath(expandDrive(share)).TrimEnd('\\')+"\\";
                string file=Path.GetFullPath(expandDrive(path));
                if(!file.StartsWith(root,StringComparison.OrdinalIgnoreCase)) return null;
                string relative=file.Substring(root.Length);
                if(relative.Length==0 || relative.Split('\\').Any(segment=>segment.Length==0 ||
                   segment.IndexOfAny(Path.GetInvalidFileNameChars())>=0)) return null;
                return relative.Replace('\\','/');
            } catch(ArgumentException) { return null; } catch(NotSupportedException) { return null; } catch(IOException) { return null; }
        }
        internal static string Record(string session) {
            Guid id;
            if(!Guid.TryParseExact(session,"D",out id)) throw new IOException("Invalid document view identifier.");
            return Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.LocalApplicationData),
                "Parallex","DocumentWindows",id.ToString("D")+".json");
        }
        internal static bool Eligible(IntPtr candidate,IntPtr parent,ICollection<IntPtr> before,string family="hwp") {
            if(candidate==IntPtr.Zero || candidate==parent || before.Contains(candidate) || GetProp(candidate,boundProperty)!=IntPtr.Zero ||
               Native.Owner(candidate)!=IntPtr.Zero || !Native.IsWindowVisible(candidate) || !Native.IsWindowEnabled(candidate) ||
               Native.IsTransient(candidate) || (family=="hwp" && !Native.SameThread(candidate,parent))) return false;
            string cls=Native.Class(candidate), parentClass=Native.Class(parent);
            if(cls!=parentClass && !(family=="hwp" && cls.StartsWith("HwndWrapper[hwp.exe;",StringComparison.OrdinalIgnoreCase) &&
                                    parentClass.StartsWith("HwndWrapper[hwp.exe;",StringComparison.OrdinalIgnoreCase))) return false;
            return Native.Pid(candidate)==Native.Pid(parent) && Name(Native.Title(candidate),false,family)!=null;
        }
        internal bool IsLive() {
            var w=new IntPtr(handle);
            return Native.IsWindow(w) && Native.Pid(w)==pid && GetProp(w,prefix+session)==marker;
        }
        internal static DocumentWindowBinding Load(string id,string parent,string family="hwp") {
            string record=Record(id);
            if(!File.Exists(record)) return null;
            var saved=new JavaScriptSerializer().Deserialize<DocumentWindowBinding>(File.ReadAllText(record));
            return saved!=null && saved.session==id && saved.parent==parent && (saved.family ?? "hwp")==family?saved:null;
        }
        internal static DocumentWindowBinding Pin(IntPtr w,string id,string parent,string name,string family="hwp") {
            if(!SetProp(w,prefix+id,marker) || !SetProp(w,boundProperty,marker)) throw new IOException("Could not identify the new document window.");
            var pinned=new DocumentWindowBinding { parent=parent,session=id,name=name,family=family,pid=Native.Pid(w),handle=w.ToInt64() };
            string record=Record(id);
            Directory.CreateDirectory(Path.GetDirectoryName(record));
            WriteRecord(record,pinned);
            return pinned;
        }
        internal void RememberName(string current) {
            if(name==current) return;
            var updated=(DocumentWindowBinding)MemberwiseClone();
            updated.name=current;
            WriteRecord(Record(session),updated,true);
            name=current;
        }
        static void WriteRecord(string path,object data,bool replace=false) {
            if(!replace && File.Exists(path)) return;
            string temp=path+"."+Guid.NewGuid().ToString("N")+".tmp";
            try {
                File.WriteAllText(temp,new JavaScriptSerializer().Serialize(data),new UTF8Encoding(false));
                if(replace) File.Replace(temp,path,null);
                else File.Move(temp,path);
            } finally { if(File.Exists(temp)) File.Delete(temp); }
        }
        internal void Publish(string parentDir) {
            string child=Path.Combine(Path.GetDirectoryName(parentDir),session);
            Directory.CreateDirectory(Path.Combine(child,"input"));
            WriteRecord(Path.Combine(child,"request.json"),new {session=session,parentSession=parent,family=family ?? "hwp",title=name});
            WriteRecord(Path.Combine(parentDir,"new-doc-"+session+".json"),new {session=session});
        }
        static object Property(object obj,string name) {
            return obj.GetType().InvokeMember(name,System.Reflection.BindingFlags.GetProperty,null,obj,null);
        }
        internal static string NewBlankName(IntPtr window,ICollection<IntPtr> before,int createdId,int activeId) {
            if(createdId!=activeId || before.Contains(window) || !Native.IsWindow(window) ||
               !Native.IsWindowVisible(window) || Native.Owner(window)!=IntPtr.Zero) return null;
            return Name(Native.Title(window),false);
        }
        internal static DocumentWindowBinding Launch(string id) {
            lock(CreationLock) {
                // Hancom can return an existing application from CoCreateInstance.
                // Add(false) requests a new top-level document, even with a file open.
                object app=null,docs=null,doc=null,windows=null,window=null,active=null;
                try {
                    app=Activator.CreateInstance(Type.GetTypeFromProgID("HWPFrame.HwpObject",true));
                    docs=Property(app,"XHwpDocuments");
                    windows=Property(app,"XHwpWindows");
                    var before=new HashSet<IntPtr>();
                    if(!Native.EnumWindows((existing,state)=>{before.Add(existing); return true;},IntPtr.Zero))
                        throw new IOException("Could not enumerate the existing windows.");
                    const System.Reflection.BindingFlags method=System.Reflection.BindingFlags.InvokeMethod;
                    doc=docs.GetType().InvokeMember("Add",method,null,docs,new object[]{false});
                    int createdId=Convert.ToInt32(Property(doc,"DocumentID"));
                    doc.GetType().InvokeMember("SetActive_XHwpDocument",method,null,doc,null);
                    window=Property(windows,"Active_XHwpWindow");
                    var w=new IntPtr(Convert.ToInt64(Property(window,"WindowHandle")));
                    active=Property(docs,"Active_XHwpDocument");
                    int activeId=Convert.ToInt32(Property(active,"DocumentID"));
                    if(createdId!=activeId || before.Contains(w) || !Native.IsWindow(w))
                        throw new IOException("Hancom did not activate a new document window.");
                    using(var process=Process.GetProcessById((int)Native.Pid(w))) {
                        if(!process.ProcessName.Equals("Hwp",StringComparison.OrdinalIgnoreCase)) throw new IOException("Unexpected Hancom application.");
                    }
                    var wait=Stopwatch.StartNew();
                    do {
                        string name=NewBlankName(w,before,createdId,activeId);
                        if(name!=null) return Pin(w,id,null,name);
                        Thread.Sleep(50);
                    } while(wait.ElapsedMilliseconds<4000 && Native.IsWindow(w));
                    throw new IOException("Hancom did not show the new blank document.");
                } finally {
                    foreach(object value in new[]{active,window,windows,doc,docs,app})
                        if(value!=null && Marshal.IsComObject(value)) Marshal.ReleaseComObject(value);
                }
            }
        }
    }

    internal sealed class OfficeWindowPath {
        [DllImport("user32")] static extern bool EnumChildWindows(IntPtr parent,Native.WindowIterator iter,IntPtr state);
        [DllImport("oleacc.dll")] static extern int AccessibleObjectFromWindow(IntPtr window,uint objectId,
            ref Guid iid,[MarshalAs(UnmanagedType.Interface)] out object result);
        static object Property(object value,string name) {
            return value.GetType().InvokeMember(name,System.Reflection.BindingFlags.GetProperty,null,value,null);
        }
        internal static string FullName(IntPtr root,string family) {
            string pane=family=="word"?"_WwG":family=="excel"?"EXCEL7":"paneClassDC";
            var panes=new List<IntPtr>();
            EnumChildWindows(root,(w,state)=>{
                string cls=Native.Class(w);
                if((cls==pane || (family=="powerpoint" && cls=="mdiClass")) &&
                   Native.Root(w)==root && Native.Pid(w)==Native.Pid(root)) panes.Add(w);
                return true;
            },IntPtr.Zero);
            foreach(IntPtr w in panes) {
                object window=null,sheet=null,document=null;
                try {
                    var dispatch=new Guid("00020400-0000-0000-C000-000000000046");
                    if(AccessibleObjectFromWindow(w,0xfffffff0,ref dispatch,out window)!=0 || window==null) continue;
                    if(family=="excel") {
                        sheet=Property(window,"ActiveSheet");
                        document=Property(sheet,"Parent");
                    } else document=Property(window,family=="word"?"Document":"Presentation");
                    string path=Property(document,"FullName") as string;
                    if(!String.IsNullOrEmpty(path)) return path;
                } catch(COMException) { } catch(System.Reflection.TargetInvocationException) { }
                  catch(MissingMethodException) { } catch(NullReferenceException) { }
                finally {
                    foreach(object value in new[]{document,sheet,window})
                        if(value!=null && Marshal.IsComObject(value)) Marshal.ReleaseComObject(value);
                }
            }
            return null;
        }
        System.Threading.Tasks.Task<string> pending;
        string pendingCaption,caption,path;
        DateTime next,validUntil;

        internal string SharedFile(DocumentWindowBinding pin,string current,string share) {
            DateTime now=DateTime.UtcNow;
            if(caption!=current) { path=null; caption=current; next=DateTime.MinValue; }
            if(pending!=null && pending.IsCompleted) {
                if(pending.Status==System.Threading.Tasks.TaskStatus.RanToCompletion && pendingCaption==current) {
                    path=pending.Result; validUntil=now.AddSeconds(4);
                } else if(pending.IsFaulted) { var ignored=pending.Exception; }
                pending=null;
            }
            if(now>=next && pending==null) {
                next=now.AddSeconds(1.5); pendingCaption=current;
                // Office may be busy in a modal dialog. Never wait on it in the capture/input loop.
                pending=System.Threading.Tasks.Task.Factory.StartNew(()=>{
                    if(!pin.IsLive()) return null;
                    IntPtr root=new IntPtr(pin.handle);
                    string full=FullName(root,pin.family);
                    return pin.IsLive() && Native.Title(root)==current ?
                        DocumentWindowBinding.RelativeSharedFile(full,share,DocumentWindowBinding.ExpandDrive) : null;
                });
            }
            return now<validUntil ? path : null;
        }
    }

    internal sealed class OpenRequestIssue {
        readonly string path;
        DateTime nextCheck;
        public string Message { get; private set; }
        internal OpenRequestIssue(string path) { this.path=path; }

        // The edit worker writes fixed codes locally. Never display exception
        // strings, document paths or any other content from a request file.
        static string Describe(string code) {
            switch(code) {
                case "copying": return "Windows로 문서를 복사하고 있어요…";
                case "transfer": return "작업 파일을 준비하지 못해 다시 시도하고 있어요. Windows 공유 폴더의 연결과 디스크 공간을 확인해 주세요.";
                case "size": return "Windows 공유 폴더의 크기 제한으로 문서를 복사하지 못했어요. 전송을 다시 시도하고 있어요.";
                case "denied": return "Windows에서 문서에 접근할 권한이 없어 다시 시도하고 있어요. 폴더 권한을 확인해 주세요.";
                case "launch": return "Windows에서 문서 프로그램을 열지 못해 다시 시도하고 있어요. 프로그램 설치와 파일 연결을 확인해 주세요.";
                case "invalid": return "Windows 작업 파일이나 열기 요청을 확인할 수 없어요. Finder에서 문서를 다시 열어 주세요.";
                default: return null;
            }
        }
        internal bool Refresh(DateTime now) {
            if(now<nextCheck) return false;
            nextCheck=now.AddSeconds(1);
            string code=null;
            try {
                var file=new FileInfo(path);
                if(file.Exists && file.Length<=32) code=File.ReadAllText(path);
            } catch(IOException) { return false; }
              catch(UnauthorizedAccessException) { return false; }
            string message=Describe(code);
            if(Message==message) return false;
            Message=message;
            return true;
        }
    }

    internal struct ClipboardSample {
        public IntPtr Foreground,Owner;
        public uint Sequence;
        public uint? InputTime;

        internal static ClipboardSample Read() {
            var s=new ClipboardSample { Sequence=Native.GetClipboardSequenceNumber(),Foreground=Native.GetForegroundWindow(),
                Owner=Native.GetClipboardOwner(),InputTime=Native.LastInputTime() };
            if(s.Sequence!=Native.GetClipboardSequenceNumber()) s.Sequence=0;
            return s;
        }
    }
    // One WindowService serves every document on this Windows desktop. Keep only
    // the active gesture and the latest authenticated native clipboard selection.
    internal sealed class NativeClipboardCopies {
        string watching, confirmed;
        IntPtr sourceWindow, confirmedWindow, owner;
        uint sourceProcess, baseline, sequence, renderSequence;
        uint? confirmedInput;
        bool watchUninterrupted, confirmedUninterrupted;
        DateTime until, allowFocusChangeAt;
        internal ViewEvent WaitingPaste { get; private set; }
        string waitingSource, waitingDestination, abandoned;
        bool sourceCopySeen;

        bool BeforeSourceCopy(string session) {
            return WaitingPaste!=null && waitingSource!=null && !sourceCopySeen &&
                String.Equals(session,waitingSource,StringComparison.OrdinalIgnoreCase);
        }
        internal ViewEvent BeginPaste(ViewEvent paste,string destination,out int timeout) {
            Guid parsed;
            bool crossSession=Guid.TryParseExact(paste.copySession,"D",out parsed) &&
                !String.Equals(paste.copySession,destination,StringComparison.OrdinalIgnoreCase);
            timeout=crossSession ? 5000 : 900;
            // The source worker can still be processing an earlier paste from its
            // own ordered queue. Let it finish without replacing the later intent.
            if(BeforeSourceCopy(destination)) return WaitingPaste;
            WaitingPaste=paste; waitingDestination=destination;
            waitingSource=crossSession ? paste.copySession : null;
            sourceCopySeen=watching==paste.origin || Confirmed(paste.origin);
            return paste;
        }
        internal void EndPaste(ViewEvent paste) {
            if(WaitingPaste==paste) WaitingPaste=null;
        }
        internal void SessionStopped(string session) {
            if(String.Equals(session,waitingDestination,StringComparison.OrdinalIgnoreCase) ||
                String.Equals(session,waitingSource,StringComparison.OrdinalIgnoreCase)) WaitingPaste=null;
        }
        internal bool Abandoned(string id) { return id!=null && id==abandoned; }
        internal void FocusInput(ViewEvent input,string session,bool dragging=false) {
            if(WaitingPaste==null) return;
            if(input!=null) {
                if((input.type=="key" && !input.down) || (input.type=="mouse" &&
                    (input.action=="up" || (input.action=="move" && !dragging)))) return;
                if(input.type=="copy" && input.clip==WaitingPaste.origin && (waitingSource==null ||
                    String.Equals(session,waitingSource,StringComparison.OrdinalIgnoreCase))) {
                    sourceCopySeen=true;
                    return;
                }
                // The two shared-folder queues can arrive seconds apart. Events
                // before Ctrl+C in that source's queue precede the paste as well.
                if(BeforeSourceCopy(session)) return;
            }
            WaitingPaste=null;
        }

        internal void Watch(string id, IntPtr window, uint process, uint before, DateTime deadline, bool copyCommand) {
            if(watching!=id) Cancel(watching);
            if(abandoned==id) abandoned=null;
            NewInput();
            watching=id; sourceWindow=window; sourceProcess=process; baseline=before; until=deadline;
            watchUninterrupted=true;
            allowFocusChangeAt=copyCommand ? DateTime.UtcNow.AddMilliseconds(120) : DateTime.MinValue;
        }
        internal bool Watching { get { return watching!=null; } }
        internal bool AwaitingFocusChange(IntPtr foreground,DateTime now) {
            return watching!=null && foreground==sourceWindow && now<allowFocusChangeAt;
        }
        internal bool Confirmed(string id) { return id!=null && id==confirmed; }
        internal void Cancel(string id) {
            if(id==null || watching!=id) return;
            watching=null; abandoned=id;
            if(WaitingPaste!=null && WaitingPaste.origin==id) WaitingPaste=null;
        }
        internal void LeaveForeground(IntPtr window) {
            if(window==sourceWindow) Cancel(watching);
            if(window==confirmedWindow) confirmedUninterrupted=false;
        }
        internal void NewInput() {
            watchUninterrupted=false; confirmedUninterrupted=false; renderSequence=0;
        }
        internal void Observe(IntPtr foreground, IntPtr currentOwner, uint ownerProcess, uint current, DateTime now,uint? inputTime=null) {
            if(now>until) Cancel(watching);
            if(watching==null || foreground!=sourceWindow || currentOwner==IntPtr.Zero ||
                ownerProcess!=sourceProcess || current==0 || current==baseline) return;
            if(confirmed!=null && confirmed!=watching) abandoned=confirmed;
            confirmed=watching; sequence=current; owner=currentOwner; watching=null;
            confirmedWindow=foreground; confirmedInput=inputTime; confirmedUninterrupted=watchUninterrupted; renderSequence=0;
        }
        internal bool Matches(string id, uint current, IntPtr currentOwner) {
            return Confirmed(id) && current==sequence && currentOwner==owner;
        }
        internal bool MayVerifyRender(string id,ClipboardSample sample) {
            return Confirmed(id) && confirmedUninterrupted && sample.Sequence!=0 && sample.Owner==owner &&
                sample.Foreground==confirmedWindow && confirmedInput.HasValue && sample.InputTime==confirmedInput;
        }
        internal bool CanRead(string id,ClipboardSample sample) {
            return Matches(id,sample.Sequence,sample.Owner) || (MayVerifyRender(id,sample) && sample.Sequence==renderSequence);
        }
        internal bool FinishRead(string id,ClipboardSample before,ClipboardSample after,bool complete) {
            if(before.Owner!=after.Owner || !CanRead(id,before)) return false;
            if(before.Sequence==after.Sequence && Matches(id,after.Sequence,after.Owner)) {
                if(complete) confirmedUninterrupted=false;
                return complete;
            }
            // OLE GetData can render a delayed format and advance the sequence.
            // Never expose that generation until a fresh read stays stable.
            if(!MayVerifyRender(id,before) || !MayVerifyRender(id,after) || before.InputTime!=after.InputTime) return false;
            if(before.Sequence!=after.Sequence) {
                renderSequence=after.Sequence;
                return false;
            }
            if(!complete) return false;
            sequence=after.Sequence; renderSequence=0; confirmedUninterrupted=false;
            return true;
        }
    }

    internal class Session {
        readonly JavaScriptSerializer json = new JavaScriptSerializer();
        readonly string dir;
        readonly ViewRequest req;
        readonly HashSet<int> pressed = new HashSet<int>();
        readonly Dictionary<string,IntPtr> buttons = new Dictionary<string,IntPtr>();
        IntPtr main, displayed, previousBase, pointerRoot;
        DateTime lastPointer, lastKeyboard;
        string pointerClipboardId;
        bool pointerClipboardDirect;
        IntPtr pointerClipboardWindow;
        DateTime pointerClipboardUntil;
        FrameLayout layout;
        readonly List<FrameLayout> published=new List<FrameLayout>();
        IntPtr failedPopup;
        Rectangle failedPopupRect;
        Dictionary<IntPtr,IntPtr> popupParents=new Dictionary<IntPtr,IntPtr>();
        HashSet<IntPtr> previousVisible=new HashSet<IntPtr>();
        byte[] previousPixels;
        bool encodedLossless,frameDelivered;
        [DllImport("msvcrt.dll", CallingConvention=CallingConvention.Cdecl)]
        static extern int memcmp(IntPtr address, [In] byte[] bytes, UIntPtr count);
        // Compare the captured bitmap before image compression. Most idle frames are identical.
        bool SamePixels(Bitmap bitmap, bool allowReuse) {
            var data=bitmap.LockBits(new Rectangle(0,0,bitmap.Width,bitmap.Height),ImageLockMode.ReadOnly,PixelFormat.Format24bppRgb);
            try {
                if(data.Stride<=0) return false;
                int length=checked(data.Stride*bitmap.Height);
                if(previousPixels==null || previousPixels.Length!=length) previousPixels=new byte[length];
                else if(allowReuse && memcmp(data.Scan0,previousPixels,(UIntPtr)(uint)length)==0) return true;
                Marshal.Copy(data.Scan0,previousPixels,0,length);
                return false;
            } finally { bitmap.UnlockBits(data); }
        }
        long seq = DateTime.UtcNow.Ticks;
        long lastInput;
        string lastFrameName;
        bool inactive;
        Viewport requestedViewport;
        Viewport appliedViewport;
        IntPtr resizedWindow;
        uint appliedDpi;
        Rectangle appliedWorkArea;
        bool canResize;
        string workingName;
        IntPtr boundWindow;
        uint boundPid;
        DateTime nextSiblingCheck;
        string closeRequest,closeState;
        bool sawCloseDialog;
        DateTime closeTransition;
        string bindingPath;
        bool restoredName;
        DateTime nextExcelOpenCheck;
        bool excelOpenFinished;
        FileSystemWatcher excelOwnerFiles;
        volatile bool excelOwnerObserved;
        readonly ExcelOpenObservation excelOpenObservation=new ExcelOpenObservation();
        DocumentWindowBinding childBinding,pendingChild;
        bool documentEnded,launchAttempted;
        DateTime emptyOfficeSince;
        string launchError,nativeCaption,nativeSharedPath;
        readonly OpenRequestIssue openRequestIssue;
        readonly OfficeWindowPath officePath=new OfficeWindowPath();
        List<IntPtr> beforeInput,stepWindows;
        DateTime newDocumentUntil;
        static volatile Session lastNewInput;
        bool NativeDocument { get { return req.launchBlank || req.parentSession!=null; } }

        static readonly Dictionary<string,string> processNames = new Dictionary<string,string> {
            {"hwp","Hwp"}, {"word","WINWORD"}, {"excel","EXCEL"}, {"powerpoint","POWERPNT"}
        };
        static readonly Dictionary<string,string> formatFamilies = new Dictionary<string,string>(StringComparer.OrdinalIgnoreCase) {
            {".hwp","hwp"}, {".hwpx","hwp"}, {".doc","word"}, {".docx","word"},
            {".xls","excel"}, {".xlsx","excel"}, {".ppt","powerpoint"}, {".pptx","powerpoint"}
        };

        public Session(string directory) {
            dir=directory;
            req=json.Deserialize<ViewRequest>(File.ReadAllText(Path.Combine(dir,"request.json")));
            if (req==null || req.session!=Path.GetFileName(dir) || String.IsNullOrWhiteSpace(req.title) ||
                (req.family==null || !processNames.ContainsKey(req.family))) throw new IOException("Invalid document request.");
            workingName=req.title;
            Directory.CreateDirectory(Path.Combine(dir,"input"));
            if(NativeDocument) {
                Guid id;
                if((req.launchBlank && req.family!="hwp") || (req.parentSession!=null && (req.launchBlank || !Guid.TryParseExact(req.parentSession,"D",out id))))
                    throw new IOException("Invalid native document view.");
                childBinding=DocumentWindowBinding.Load(req.session,req.parentSession,req.family);
                if(childBinding==null && req.parentSession!=null) documentEnded=true;
            } else {
                RestoreBinding();
                if(bindingPath!=null) openRequestIssue=new OpenRequestIssue(Path.Combine(
                    Environment.GetFolderPath(Environment.SpecialFolder.LocalApplicationData),"Parallex","OpenErrors",req.session+".txt"));
            }
        }
        string EditDirectory() {
            Guid id;
            string editSession=req.editSession ?? (req.folderHint==req.session ? req.session : null);
            if(!Guid.TryParseExact(req.session,"D",out id) || !Guid.TryParseExact(editSession,"D",out id)) return null;
            return Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.LocalApplicationData),"Parallex","Edits",editSession);
        }
        bool WorkingFile(FileInfo file) {
            string family;
            bool supported=formatFamilies.TryGetValue(file.Extension,out family) && family==req.family;
            return supported && !file.Name.StartsWith("~") && file.Exists && (file.Attributes&(FileAttributes.Hidden|FileAttributes.ReparsePoint))==0;
        }
        static bool ProcessExists(int id) {
            try { using(var p=Process.GetProcessById(id)) { return !p.HasExited; } }
            catch(ArgumentException) { return false; }
        }
        static bool WorkbookInUse(string target) {
            if(File.Exists(Path.Combine(Path.GetDirectoryName(target),"~$"+Path.GetFileName(target)))) return true;
            try { using(File.Open(target,FileMode.Open,FileAccess.Read,FileShare.None)) { return false; } }
            catch(IOException) { return true; }
            catch(UnauthorizedAccessException) { return true; }
        }
        void FinishExcelOpen() {
            excelOpenFinished=true;
            if(excelOwnerFiles!=null) { excelOwnerFiles.Dispose(); excelOwnerFiles=null; }
        }
        void CheckExcelOpen(List<IntPtr> windows) {
            if(excelOpenFinished || req.family!="excel" || NativeDocument || bindingPath==null) return;
            if(boundWindow!=IntPtr.Zero || documentEnded || closeRequest!=null) { FinishExcelOpen(); return; }
            DateTime now=DateTime.UtcNow;
            if(now<nextExcelOpenCheck) return;
            nextExcelOpenCheck=now.AddSeconds(1);
            var receipt=Path.ChangeExtension(bindingPath,"excel-open");
            if(!File.Exists(receipt)) return;
            try {
                var launch=json.Deserialize<ExcelOpenReceipt>(File.ReadAllText(receipt));
                if(launch==null || launch.name!=req.title || Path.GetFileName(launch.name)!=launch.name ||
                   launch.relay<=0 || launch.existing==null || launch.existing.Length==0) { FinishExcelOpen(); return; }
                string target=Path.Combine(Path.GetDirectoryName(bindingPath),launch.name);
                if(!WorkingFile(new FileInfo(target)) || File.Exists(bindingPath) || File.Exists(Path.Combine(dir,"closed")) ||
                   File.Exists(Path.Combine(dir,"document-closed"))) { FinishExcelOpen(); return; }
                // Preserve an open followed by a quick native close, even between UI polls.
                if(excelOwnerFiles==null) {
                    excelOwnerFiles=new FileSystemWatcher(Path.GetDirectoryName(target),"~$*");
                    excelOwnerFiles.Created+=(s,e)=>excelOwnerObserved=true;
                    excelOwnerFiles.Renamed+=(s,e)=>excelOwnerObserved=true;
                    excelOwnerFiles.Error+=(s,e)=>excelOwnerObserved=true;
                    excelOwnerFiles.EnableRaisingEvents=true;
                }
                var peers=windows.Where(w=>Native.Class(w)=="XLMAIN" && launch.existing.Contains((int)Native.Pid(w)) && Family(w)).ToArray();
                bool busy=peers.Length==0 || peers.Any(w=>!Native.IsWindowEnabled(w) || Native.IsHungAppWindow(w) ||
                    (Native.GetLastActivePopup(w)!=w && Native.IsWindowVisible(Native.GetLastActivePopup(w))));
                bool documentSeen=excelOwnerObserved || File.Exists(Path.Combine(Path.GetDirectoryName(target),"~$"+launch.name)) ||
                    peers.Any(w=>MatchesName(Normal(Native.Title(w)),launch.name));
                var action=excelOpenObservation.Observe(now,File.GetLastWriteTimeUtc(receipt),ProcessExists(launch.relay),busy,documentSeen);
                if(action==ExcelOpenAction.Wait) return;
                FinishExcelOpen();
                if(action==ExcelOpenAction.Stop || stopping || WorkbookInUse(target)) { File.Delete(receipt); return; }
                // Removing a local one-shot receipt also prevents replays after a helper restart.
                File.Move(receipt,receipt+".retried");
                using(Process.Start(new ProcessStartInfo("excel.exe","/x \""+target+"\"") { UseShellExecute=true })) { }
            } catch(IOException) { FinishExcelOpen(); }
              catch(UnauthorizedAccessException) { FinishExcelOpen(); }
              catch(ArgumentException) { FinishExcelOpen(); }
              catch(InvalidOperationException) { FinishExcelOpen(); }
              catch(System.ComponentModel.Win32Exception) {
                FinishExcelOpen();
                launchError="Windows에서 Excel 통합 문서를 열지 못했어요. Excel 상태를 확인해 주세요.";
              }
        }
        void RestoreBinding() {
            string work=EditDirectory();
            if(work==null) return;
            bindingPath=Path.Combine(work,"view-"+req.session+".binding");
            if(File.Exists(bindingPath)) {
                try {
                    var saved=json.Deserialize<DocumentBinding>(File.ReadAllText(bindingPath));
                    if(saved!=null && !String.IsNullOrEmpty(saved.name) && Path.GetFileName(saved.name)==saved.name &&
                       WorkingFile(new FileInfo(Path.Combine(work,saved.name)))) {
                        workingName=saved.name; restoredName=workingName!=req.title;
                        var window=new IntPtr(saved.handle);
                        if(Native.IsWindow(window) && Native.Pid(window)==saved.pid && Family(window)) {
                            using(var p=Process.GetProcessById((int)saved.pid)) {
                                if(p.StartTime.ToUniversalTime().Ticks==saved.processStart) {
                                    boundWindow=window; boundPid=saved.pid; return;
                                }
                            }
                        }
                    }
                } catch(ArgumentException) {} catch(InvalidOperationException) {}
            }
            // A pre-upgrade worker only has the basename last displayed by its Mac peer.
            string marker=Path.Combine(dir,"working-name");
            if(!File.Exists(marker)) return;
            string name=File.ReadAllText(marker);
            if(!String.IsNullOrEmpty(name) && Path.GetFileName(name)==name && WorkingFile(new FileInfo(Path.Combine(work,name)))) {
                workingName=name; restoredName=workingName!=req.title;
            }
        }
        void RememberBinding() {
            if(bindingPath==null || !Directory.Exists(Path.GetDirectoryName(bindingPath))) return;
            try {
                using(var p=Process.GetProcessById((int)boundPid)) {
                    var saved=new DocumentBinding { handle=boundWindow.ToInt64(),pid=boundPid,
                        processStart=p.StartTime.ToUniversalTime().Ticks,name=workingName };
                    string temp=bindingPath+".tmp";
                    File.WriteAllText(temp,json.Serialize(saved));
                    if(File.Exists(bindingPath)) File.Replace(temp,bindingPath,null); else File.Move(temp,bindingPath);
                }
            } catch(IOException) {} catch(UnauthorizedAccessException) {} catch(ArgumentException) {} catch(InvalidOperationException) {}
        }
        readonly AutoResetEvent wake=new AutoResetEvent(false);
        volatile DirectEndpoint endpoint;
        volatile WindowLink link;
        volatile bool stopping;
        Thread worker;
        public bool Ended { get { return worker!=null && !worker.IsAlive; } }
        bool drainLegacy;
        long lastSentAck;
        DateTime nextConnect, recentInput;
        public bool Connected { get { var current=link; return current!=null && current.Open; } }
        public void SetEndpoint(DirectEndpoint value) { endpoint=value; wake.Set(); }
        public void Stop() {
            stopping=true; wake.Set();
            lock(inputLock) nativeCopies.SessionStopped(req.session);
        }
        public void Start(string local) {
            worker=new Thread(delegate() {
                Native.SetThreadDpiAwarenessContext(new IntPtr(-4));
                try {
                    while(!stopping) {
                        try {
                            RecoverDirectClipboard();
                            if(link!=null && !link.Open) {
                                // Release any held keys on losing the document channel.
                                Release(); link.Dispose(); link=null; previousPixels=null; inactive=false;
                                nextConnect=DateTime.UtcNow.AddMilliseconds(350);
                            }
                            var ep=endpoint;
                            if(link==null && ep!=null && DateTime.UtcNow>=nextConnect) {
                                nextConnect=DateTime.UtcNow.AddSeconds(3);
                                try {
                                    link=WindowLink.Connect(ep,req.session,wake);
                                    if(link!=null) { drainLegacy=true; previousPixels=null; inactive=false; }
                                } catch(IOException) {} catch(SocketException) {} catch(FormatException) {} catch(ArgumentException) {}
                            }
                            DateTime started=DateTime.UtcNow;
                            if(Native.HasDesktop()) Step(Native.Visible()); else Unavailable();
                            int interval=Connected ? (DateTime.UtcNow<recentInput ? 17 : 95) : 65;
                            int delay=Math.Max(1,interval-(int)(DateTime.UtcNow-started).TotalMilliseconds);
                            wake.WaitOne(delay);
                        } catch(Exception e) {
                            if(link!=null && (e is IOException || e is SocketException || e is ObjectDisposedException)) {
                                link.Dispose();
                            } else WindowService.Log(local,e);
                            wake.WaitOne(50);
                        }
                    }
                } finally {
                    if(link!=null) link.Dispose();
                    try { Close(); } catch(Exception e) { WindowService.Log(local,e); }
                    // Wake is still accessible to a finishing socket reader; it will be reclaimed with this session.
                }
            });
            worker.IsBackground=true;
            worker.SetApartmentState(ApartmentState.STA);
            worker.Start();
        }
        static string Normal(string s) { return s.Normalize(NormalizationForm.FormC).ToUpperInvariant(); }
        static bool MatchesName(string title,string filename) {
            string file=Normal(Path.GetFileName(filename));
            string stem=Path.GetFileNameWithoutExtension(file);
            return new[]{file,stem}.Any(name=>{
                if(name.Length==0 || !title.StartsWith(name,StringComparison.Ordinal)) return false;
                string suffix=title.Substring(name.Length);
                if(suffix.Length==0 || suffix[0]=='[' || suffix[0]=='*') return true;
                if(!Char.IsWhiteSpace(suffix[0])) return false;
                suffix=suffix.TrimStart();
                // Word Preview adds variable spacing before the title separator in compatibility mode.
                return new[]{"- ","– ","— ","• ","[","*"}.Any(s=>suffix.StartsWith(s,StringComparison.Ordinal));
            });
        }
        bool MatchesFolder(string caption) {
            string expected=EditDirectory();
            if(req.family!="hwp" || expected==null) return true;
            // Hancom includes the full directory in brackets. Reject a same-name
            // document from another folder, including one already open at launch.
            var match=System.Text.RegularExpressions.Regex.Match(caption,@"\[((?:[A-Z]:\\|\\\\).*?)\]\s*(?:[-–—]|$)");
            if(!match.Success) return true;
            return String.Equals(match.Groups[1].Value.TrimEnd('\\'),Normal(expected).TrimEnd('\\'),StringComparison.Ordinal);
        }
        bool MatchesTitle(IntPtr w) {
            if(NativeDocument) return childBinding!=null && childBinding.IsLive() && childBinding.handle==w.ToInt64() &&
                DocumentWindowBinding.Name(Native.Title(w),true,req.family)==workingName;
            string title=Normal(Native.Title(w));
            return MatchesFolder(title) && MatchesName(title,workingName);
        }
        bool Family(IntPtr w) {
            try { using(var p=Process.GetProcessById((int)Native.Pid(w))) {
                return String.Equals(p.ProcessName,processNames[req.family],StringComparison.OrdinalIgnoreCase);
            }} catch(ArgumentException) { return false; }
        }
        void ArmNewDocument() {
            if(main==IntPtr.Zero || stepWindows==null) return;
            lastNewInput=this;
            beforeInput=stepWindows;
            newDocumentUntil=DateTime.UtcNow.AddSeconds(4);
        }
        void DiscoverDocument() {
            if(pendingChild!=null) { pendingChild.Publish(dir); pendingChild=null; }
            if(beforeInput==null || lastNewInput!=this || DateTime.UtcNow>newDocumentUntil || main==IntPtr.Zero) return;
            // A concurrent Home launch can bring its own blank to the foreground.
            if(!Monitor.TryEnter(DocumentWindowBinding.CreationLock)) return;
            try {
                IntPtr fg=Native.GetForegroundWindow();
                if(!DocumentWindowBinding.Eligible(fg,main,beforeInput,req.family)) return;
                beforeInput=null;
                pendingChild=DocumentWindowBinding.Pin(fg,Guid.NewGuid().ToString("D"),req.session,DocumentWindowBinding.Name(Native.Title(fg),false,req.family),req.family);
            } finally { Monitor.Exit(DocumentWindowBinding.CreationLock); }
            pendingChild.Publish(dir); pendingChild=null;
        }
        IntPtr FindNativeDocument(List<IntPtr> windows) {
            if(documentEnded || launchError!=null) return IntPtr.Zero;
            if(childBinding==null && req.launchBlank && !launchAttempted) {
                launchAttempted=true;
                try { childBinding=DocumentWindowBinding.Launch(req.session); }
                catch(Exception e) {
                    launchError="Windows에서 한글을 시작하지 못했어요. 한글 설치와 로그인을 확인해 주세요.";
                    throw new IOException("Could not start Hancom.",e);
                }
            }
            if(childBinding==null || !childBinding.IsLive()) { documentEnded=true; return IntPtr.Zero; }
            boundWindow=new IntPtr(childBinding.handle); boundPid=childBinding.pid;
            string caption=Native.Title(boundWindow);
            if(EmptyBoundOfficeShell(caption,windows)) {
                if(emptyOfficeSince==DateTime.MinValue) emptyOfficeSince=DateTime.UtcNow;
                else if(DateTime.UtcNow-emptyOfficeSince>TimeSpan.FromSeconds(1)) documentEnded=true;
                return IntPtr.Zero;
            }
            emptyOfficeSince=DateTime.MinValue;
            if(!windows.Contains(boundWindow)) return IntPtr.Zero;
            if(req.family=="hwp" && caption!=nativeCaption) {
                nativeCaption=caption;
                nativeSharedPath=DocumentWindowBinding.SharedPath(caption,Path.GetDirectoryName(Path.GetDirectoryName(dir)),DocumentWindowBinding.ExpandDrive);
            }
            string name=DocumentWindowBinding.Name(caption,true,req.family);
            if(name==null) return IntPtr.Zero;
            // The request's display label is not a Hancom document name. Older
            // launch records could also contain this label during initialization.
            bool hasPriorName=childBinding.name!=null && !(req.launchBlank && childBinding.name=="한글 새 문서");
            if(hasPriorName && name!=childBinding.name && DocumentWindowBinding.Name(caption,false,req.family)!=null) {
                documentEnded=true; return IntPtr.Zero;
            }
            if(req.family!="hwp") {
                string shared=officePath.SharedFile(childBinding,caption,Path.GetDirectoryName(Path.GetDirectoryName(dir)));
                if(shared!=nativeSharedPath) { nativeSharedPath=shared; refresh=DateTime.MinValue; }
            }
            childBinding.RememberName(name);
            workingName=name;
            return boundWindow;
        }
        IntPtr FindMain(List<IntPtr> windows) {
            if(NativeDocument) return FindNativeDocument(windows);
            if(documentEnded) return IntPtr.Zero;
            if(boundWindow!=IntPtr.Zero) {
                if(!windows.Contains(boundWindow) || Native.Pid(boundWindow)!=boundPid) return IntPtr.Zero;
                var caption=Normal(Native.Title(boundWindow));
                if(!MatchesFolder(caption)) return IntPtr.Zero;
                if(MatchesName(caption,workingName)) return boundWindow;
                // Save As normally keeps the original HWND. Accept only a filename present
                // in this document's private working directory, never another app window.
                string work=EditDirectory();
                if(work==null || DateTime.UtcNow<nextSiblingCheck) return IntPtr.Zero;
                nextSiblingCheck=DateTime.UtcNow.AddMilliseconds(300);
                if(!Directory.Exists(work)) return IntPtr.Zero;
                var matches=new List<string>();
                foreach(var file in new DirectoryInfo(work).GetFiles()) {
                    if(WorkingFile(file) && MatchesName(caption,file.Name)) matches.Add(file.Name);
                }
                if(matches.Count==1) { workingName=matches[0]; RememberBinding(); return boundWindow; }
                return IntPtr.Zero;
            }
            var found=windows.Where(w=>Native.GetWindow(w,4)==IntPtr.Zero && MatchesTitle(w) && Family(w)).ToList();
            if((found.Count>1 || restoredName) && !String.IsNullOrWhiteSpace(req.folderHint))
                found=found.Where(w=>Normal(Native.Title(w)).Contains(Normal(req.folderHint))).ToList();
            if(found.Count!=1) return IntPtr.Zero;
            boundWindow=found[0]; boundPid=Native.Pid(boundWindow);
            RememberBinding();
            return boundWindow;
        }
        bool Owned(IntPtr w) {
            if(w==IntPtr.Zero || main==IntPtr.Zero) return false;
            uint pid=Native.Pid(main);
            if(Native.Pid(w)!=pid) return false;
            var root=Native.Root(w);
            var visited=new HashSet<IntPtr>();
            while(root!=IntPtr.Zero && visited.Add(root) && Native.Pid(root)==pid) {
                if(root==main) return true;
                root=Native.Owner(root);
            }
            return false;
        }
        IntPtr SurfaceBase(IntPtr w) {
            if(!Owned(w)) return IntPtr.Zero;
            w=Native.Root(w);
            var visited=new HashSet<IntPtr>();
            while(w!=main && Native.IsTransient(w) && visited.Add(w)) w=Native.Owner(w);
            return Owned(w)?w:IntPtr.Zero;
        }
        IntPtr BackgroundBase(List<IntPtr> windows) {
            if(Native.IsWindowEnabled(main)) return main;
            // Other documents can take foreground while this document is modal.
            // Retain its enabled, document-owned dialog, including nested dialogs.
            var last=SurfaceBase(Native.GetLastActivePopup(main));
            if(last!=IntPtr.Zero && Native.IsWindowVisible(last) && Native.IsWindowEnabled(last)) return last;
            if(Owned(previousBase) && Native.IsWindowEnabled(previousBase) && Native.IsWindowVisible(previousBase))
                return previousBase;
            return windows.FirstOrDefault(w=>w!=main && Native.IsWindowEnabled(w) && SurfaceBase(w)==w);
        }
        bool AdjacentSubmenu(IntPtr popup, IntPtr parent) {
            // WPF's cascading menus can be separate, ownerless HWNDs, with capture
            // staying on the first menu. Correlate a newly shown submenu with
            // actual input on a verified menu and a shared edge in screen pixels.
            if(!Native.SameThread(popup,parent)) return false;
            string cls=Native.Class(parent);
            bool wpf=cls.StartsWith("HwndWrapper[",StringComparison.Ordinal);
            if(wpf ? !Native.Class(popup).StartsWith("HwndWrapper[",StringComparison.Ordinal) : Native.Class(popup)!=cls) return false;
            var p=Native.Bounds(parent); var c=Native.Bounds(popup);
            int margin=Math.Max(8,(int)(12*Native.GetDpiForWindow(parent)/96));
            bool beside=Math.Min(Math.Abs(p.Right-c.Left),Math.Abs(c.Right-p.Left))<=margin && p.Bottom>c.Top && c.Bottom>p.Top;
            bool aboveOrBelow=Math.Min(Math.Abs(p.Bottom-c.Top),Math.Abs(c.Bottom-p.Top))<=margin && p.Right>c.Left && c.Right>p.Left;
            return beside || aboveOrBelow;
        }
        internal List<IntPtr> ResolveLayers(List<IntPtr> windows,IntPtr fg) {
            var view=SurfaceBase(fg);
            bool continuedPopup=view==IntPtr.Zero && previousBase!=IntPtr.Zero && popupParents.ContainsKey(fg) &&
                Native.IsTransient(fg) && Native.SameThread(fg,previousBase) && Owned(previousBase);
            if(continuedPopup) view=previousBase;
            bool sessionActive=view!=IntPtr.Zero;
            if(!sessionActive) view=BackgroundBase(windows);
            if(view==IntPtr.Zero) view=main;
            var gui=sessionActive?Native.Gui(fg):new Native.GuiThreadInfo();
            var focus=Native.Root(gui.focus); var capture=Native.Root(gui.capture);
            var comboList=Native.ComboList(gui.focus);
            var menuOwner=Native.Root(gui.menuOwner);
            var linked=new Dictionary<IntPtr,IntPtr>();
            var roots=new HashSet<IntPtr> { view };
            uint pid=Native.Pid(main);
            var candidates=windows.Where(w=>w!=view && Native.Pid(w)==pid && Native.IsTransient(w)).ToList();
            bool sameSession=sessionActive && previousBase==view && gui.active==fg;
            bool keyOpened=DateTime.UtcNow-lastKeyboard<TimeSpan.FromSeconds(2);
            bool pointerMoved=DateTime.UtcNow-lastPointer<TimeSpan.FromSeconds(2);
            bool added;
            do {
                added=false;
                foreach(var w in candidates) {
                    if(roots.Contains(w)) continue;
                    IntPtr owner=Native.Owner(w), parent=owner;
                    if(owner!=IntPtr.Zero) {
                        if(!roots.Contains(owner)) continue;
                    } else {
                        if(gui.active==IntPtr.Zero || !Native.SameThread(w,fg)) continue;
                        bool nativeMenu=(gui.flags&0x1c)!=0 && roots.Contains(menuOwner) && Native.NativeMenu(w);
                        if(w==capture || w==focus || w==comboList || nativeMenu) parent=view;
                        else if(sameSession && popupParents.TryGetValue(w,out parent) && roots.Contains(parent)) { }
                        else if(sameSession && !previousVisible.Contains(w)) {
                            // EnumWindows returns topmost first; a new submenu opens
                            // above, and against the side of, an existing menu.
                            int index=candidates.IndexOf(w);
                            parent=candidates.Skip(index+1).FirstOrDefault(outer=>roots.Contains(outer) &&
                                ((pointerMoved && pointerRoot==outer) || keyOpened) && AdjacentSubmenu(w,outer));
                            if(parent==IntPtr.Zero) continue;
                        } else continue;
                    }
                    roots.Add(w); linked[w]=parent; added=true;
                }
            } while(added);
            previousBase=view;
            previousVisible=new HashSet<IntPtr>(windows);
            popupParents=linked;
            var result=new List<IntPtr> { view };
            result.AddRange(windows.Where(w=>linked.ContainsKey(w)).Reverse());
            return result;
        }

        void ApplyViewport() {
            Viewport target=requestedViewport;
            if(target==null) return;
            uint dpi=Native.GetDpiForWindow(main);
            if(dpi==0) return;
            Rectangle area=Screen.FromHandle(main).WorkingArea;
            if(appliedViewport!=null && resizedWindow==main && appliedDpi==dpi && appliedWorkArea==area &&
               appliedViewport.width==target.width && appliedViewport.height==target.height &&
               appliedViewport.scale100==target.scale100 && appliedViewport.lossless==target.lossless) return;
            // The viewer displays the entire HWND rectangle, including its Office ribbon and title bar.
            // Keep that rectangle inside the guest work area because pointer dispatch uses screen coordinates.
            double pixelsPerPoint=Math.Min(target.scale100>0 ? target.scale100/100.0 : dpi/96.0,Math.Min((double)area.Width/target.width,(double)area.Height/target.height));
            int width=Math.Max(1,(int)Math.Round(target.width*pixelsPerPoint));
            int height=Math.Max(1,(int)Math.Round(target.height*pixelsPerPoint));
            if(width<=0 || height<=0) return;
            if(Native.IsZoomed(main) || Native.IsIconic(main)) {
                Native.ShowWindowAsync(main,4); // SW_SHOWNOACTIVATE; resize once restoration is complete.
                return;
            }
            Rectangle current=Native.Bounds(main);
            int x=Math.Max(area.Left,Math.Min(area.Right-width,current.Left));
            int y=Math.Max(area.Top,Math.Min(area.Bottom-height,current.Top));
            const uint keepZOrderAndFocus=0x0004 | 0x0010;
            if(current!=new Rectangle(x,y,width,height) &&
               !Native.SetWindowPos(main,IntPtr.Zero,x,y,width,height,keepZOrderAndFocus)) return;
            appliedViewport=target;
            resizedWindow=main;
            appliedDpi=dpi;
            appliedWorkArea=area;
            // Publish the accepted target even if the application's minimum size kept the frame unchanged.
            refresh=DateTime.MinValue;
        }

        public void Step(List<IntPtr> windows) {
            stepWindows=windows;
            main=FindMain(windows);
            CheckExcelOpen(windows);
            DiscoverDocument();
            ObserveClose();
            if(main==IntPtr.Zero) { Unavailable(); return; }
            if(Native.IsIconic(main)) Native.ShowWindowAsync(main,4);
            var layers=ResolveLayers(windows,Native.GetForegroundWindow());
            var view=layers[0];
            if(closeState=="sent" && view!=main) { sawCloseDialog=true; closeTransition=DateTime.MinValue; }
            canResize=view==main && layers.Count==1 && Native.IsWindowEnabled(main);
            if(canResize) ApplyViewport();
            var rectangles=layers.ToDictionary(w=>w,w=>Native.Bounds(w));
            var parent=rectangles[view];
            if(parent.Width<=0 || parent.Height<=0) { Unavailable(); return; }
            var region=parent;
            layers.RemoveAll(w=>w!=view && (rectangles[w].Width<=0 || rectangles[w].Height<=0));
            foreach(var popup in layers.Skip(1)) region=Rectangle.Union(region,rectangles[popup]);
            if(region.Width>8192 || region.Height>8192 || (long)region.Width*region.Height>20000000) { Unavailable(); return; }
            // Coordinates use each surface's geometry, even when a moving submenu
            // remains entirely inside the same desktop-space union rectangle.
            string next=String.Join("-",layers.Select(w=>w.ToInt64().ToString("x")).ToArray())+":"+
                String.Join("|",layers.Select(w=>{ var r=rectangles[w]; return r.X+","+r.Y+","+r.Width+","+r.Height; }).ToArray());
            if(layout!=null && layout.Token!=next && (layout.Layers[0]!=view ||
               buttons.Values.Any(w=>!layers.Contains(w) || layout.Rectangles[w]!=rectangles[w]))) {
                // Copy may dismiss its menu on mouse-down. Balance the mouse
                // button while its clipboard result is still being rendered.
                Release(preservePointerCopy:view==main && pointerClipboardWindow==main);
            }
            layout=new FrameLayout(next,layers,rectangles,region);
            displayed=view;
            PollClipboardCopy();
            ProcessInputs();
            // Render the windows themselves. Never copy pixels from the desktop.
            using(var bitmap = new Bitmap(region.Width,region.Height,PixelFormat.Format24bppRgb)) {
                if(layers.Count==1) {
                    using(var g=Graphics.FromImage(bitmap)) {
                        var dc=g.GetHdc(); bool ok;
                        try { ok=Native.PrintWindow(view,dc,2); } finally { g.ReleaseHdc(dc); }
                        if(!ok) { Unavailable(); return; }
                    }
                } else {
                    using(var compositor=Graphics.FromImage(bitmap)) {
                        compositor.Clear(Color.FromArgb(28,28,28));
                        foreach(var w in layers) {
                            var rect=rectangles[w];
                            if(rect.Width<=0 || rect.Height<=0 || rect.Width>8192 || rect.Height>8192) continue;
                            using(var layer=new Bitmap(rect.Width,rect.Height,PixelFormat.Format32bppRgb))
                            using(var g=Graphics.FromImage(layer)) {
                                var dc=g.GetHdc(); bool ok;
                                try { ok=Native.PrintWindow(w,dc,2); } finally { g.ReleaseHdc(dc); }
                                if(!ok) {
                                    if(w!=view) {
                                        // A menu may have just closed in response to ProcessInputs.
                                        // Keep the last frame and its input history until the next scan.
                                        if(!LiveSurface(w) || Native.Bounds(w)!=rect) return;
                                        if(failedPopup!=w || failedPopupRect!=rect) {
                                            failedPopup=w; failedPopupRect=rect;
                                            return;
                                        }
                                    }
                                    Unavailable(); return;
                                }
                                compositor.DrawImageUnscaled(layer,rect.X-region.X,rect.Y-region.Y);
                            }
                        }
                    }
                }
                failedPopup=IntPtr.Zero;
                bool sharp=requestedViewport!=null && requestedViewport.lossless;
                if(SamePixels(bitmap,frameDelivered && !inactive && lastFrameName!=null && encodedLossless==sharp && publishedToken==next)) {
                    if(DateTime.UtcNow>=refresh || (Connected && lastSentAck!=lastInput))
                        WriteFrame(lastFrameName,region,parent,view,next,null);
                    return;
                }
                byte[] bytes;
                frameDelivered=false;
                bool png=sharp;
                using(var stream=new MemoryStream()) {
                    bitmap.Save(stream,png ? ImageFormat.Png : ImageFormat.Jpeg);
                    if(png && stream.Length>16*1024*1024) {
                        png=false; stream.SetLength(0); stream.Position=0; bitmap.Save(stream,ImageFormat.Jpeg);
                    }
                    bytes=stream.ToArray();
                }
                string name=(++seq).ToString()+(png ? ".png" : ".jpg");
                if(!Connected) File.WriteAllBytes(Path.Combine(dir,name),bytes);
                WriteFrame(name,region,parent,view,next,bytes);
                if(!Connected && lastFrameName!=null) {
                    if(oldFrameName!=null) File.Delete(Path.Combine(dir,oldFrameName));
                    oldFrameName=lastFrameName;
                }
                lastFrameName=name; frameDelivered=true; encodedLossless=sharp; publishedToken=next; inactive=false;
            }
        }
        string oldFrameName;
        string publishedToken;
        DateTime refresh;
        bool EmptyBoundOfficeShell(string title,List<IntPtr> windows) {
            if(!DocumentWindowBinding.EmptyOfficeShell(title,req.family) || !Native.IsWindowEnabled(boundWindow)) return false;
            if(Native.IsWindowVisible(boundWindow)) return true;
            // Word can retain its closed HWND as a hidden "Word" shell while a second
            // document in the same process stays open. A hidden titled document is still live.
            string cls=Native.Class(boundWindow);
            return (windows ?? Native.Visible()).Any(w=>w!=boundWindow && Native.Pid(w)==boundPid &&
                Native.Class(w)==cls && Native.Owner(w)==IntPtr.Zero && DocumentWindowBinding.Name(Native.Title(w),true,req.family)!=null);
        }
        void ObserveClose() {
            if(closeState!="sent" && closeState!="returned") {
                // A native File > Close or title-bar X does not create a Mac close request.
                if(NativeDocument || req.family=="hwp" || boundWindow==IntPtr.Zero || documentEnded) return;
                if(main!=IntPtr.Zero) { emptyOfficeSince=DateTime.MinValue; return; }
                if(!Native.IsWindow(boundWindow) || Native.Pid(boundWindow)!=boundPid) documentEnded=true;
                else if(EmptyBoundOfficeShell(Native.Title(boundWindow),stepWindows)) {
                    if(emptyOfficeSince==DateTime.MinValue) emptyOfficeSince=DateTime.UtcNow;
                    else if(DateTime.UtcNow-emptyOfficeSince>TimeSpan.FromSeconds(1)) documentEnded=true;
                } else emptyOfficeSince=DateTime.MinValue;
                return;
            }
            if(!Native.IsWindow(boundWindow) || Native.Pid(boundWindow)!=boundPid) { SetCloseState("closed"); return; }
            string title=Native.Title(boundWindow).Trim();
            if(!Native.IsWindowEnabled(boundWindow) || (!Native.IsWindowVisible(boundWindow) && !EmptyBoundOfficeShell(title,stepWindows))) {
                closeTransition=DateTime.MinValue; return;
            }
            // Some apps keep the last document HWND and put an untitled document into it.
            // A hidden window, a temporary empty caption or an unrelated file is not a close acknowledgement.
            bool blank=main==IntPtr.Zero && System.Text.RegularExpressions.Regex.IsMatch(title,
                @"^(?:(?:빈\s*문서|새\s*문서|문서|Document|Untitled)\s*\d+(?:\s*[-–—\[].*)?|Microsoft Word|Word)$",
                System.Text.RegularExpressions.RegexOptions.IgnoreCase);
            if(main==IntPtr.Zero && (req.family=="excel" || req.family=="powerpoint")) {
                string app=req.family=="excel" ? "Excel" : "PowerPoint";
                blank=String.Equals(title,app,StringComparison.OrdinalIgnoreCase) ||
                    String.Equals(title,"Microsoft "+app,StringComparison.OrdinalIgnoreCase);
            }
            if(!blank && !(closeState=="sent" && sawCloseDialog && main==boundWindow)) { closeTransition=DateTime.MinValue; return; }
            if(closeTransition==DateTime.MinValue) closeTransition=DateTime.UtcNow;
            if(DateTime.UtcNow-closeTransition>TimeSpan.FromMilliseconds(550)) SetCloseState(blank?"closed":"returned");
        }
        void SetCloseState(string state) {
            closeState=state;
            refresh=DateTime.MinValue; inactive=false;
        }
        void RequestClose(InputBatch batch,FrameLayout source) {
            Guid id;
            if(!Guid.TryParseExact(batch.closeDocument,"D",out id) || batch.closeDocument==closeRequest) return;
            closeRequest=batch.closeDocument;
            closeTransition=DateTime.MinValue; sawCloseDialog=false;
            SetCloseState("rejected");
            // Check again immediately before the shortcut. A modal appearing or another
            // document taking focus between the last frame and the click must not receive it.
            if(source==null || source.Token!=layout.Token || source.Layers[0]!=main || displayed!=main ||
                workingName!=batch.workingName || !Native.IsWindowEnabled(main) || !MatchesTitle(main) ||
                !Focus(false) || Native.GetForegroundWindow()!=main) return;
            nativeCopies.FocusInput(null,req.session);
            Native.CloseDocument(req.family=="hwp");
            SetCloseState("sent");
        }
        void WriteFrame(string image,Rectangle region,Rectangle parent,IntPtr view,string next,byte[] bytes) {
            object caret=null;
            if(Native.GetForegroundWindow()==view) {
                var gui=Native.Gui(view);
                if(gui.caret!=IntPtr.Zero && Native.Root(gui.caret)==view && gui.caretRect.bottom>gui.caretRect.top) {
                    var p=new Native.Pt {x=gui.caretRect.left,y=gui.caretRect.bottom};
                    if(Native.ClientToScreen(gui.caret,ref p) && region.Contains(p.x,p.y))
                        caret=new {x=p.x-region.Left,y=p.y-region.Top};
                }
            }
            var meta=new {type="frame",officeClipboard=true,nativeClipboardPaste=true,applied=lastInput,image=image,title=Native.Title(view),width=region.Width,height=region.Height,
                baseRect=new {x=parent.X-region.X,y=parent.Y-region.Y,width=parent.Width,height=parent.Height},
                window=next,seq=seq,dialog=view!=main,resizable=canResize,dpi=Native.GetDpiForWindow(view),viewport=appliedViewport,
                workArea=new {width=appliedWorkArea.Width,height=appliedWorkArea.Height},
                workingName=workingName,nativeSharedPath=nativeSharedPath,caret=caret,closeRequest=closeRequest,closeState=closeState};
            if(link!=null) link.Write(meta,bytes); else Write("frame.json",meta);
            if(published.Count==0 || published[0].Token!=next) {
                published.RemoveAll(f=>f.Token==next);
                published.Insert(0,layout);
                if(published.Count>8) published.RemoveAt(8);
            }
            lastSentAck=lastInput; refresh=DateTime.UtcNow.AddSeconds(2);
        }
        void Write(string name,object value) {
            File.WriteAllText(Path.Combine(dir,name), json.Serialize(value), new UTF8Encoding(false));
        }
        public void Unavailable() {
            pendingCopy=null;
            Release(); layout=null; published.Clear();
            previousBase=IntPtr.Zero; popupParents.Clear(); previousVisible.Clear();
            if(link!=null) link.Drain(); // Do not replay input submitted while the window was unavailable.
            var issue=boundWindow==IntPtr.Zero ? openRequestIssue : null;
            bool issueChanged=issue!=null && issue.Refresh(DateTime.UtcNow);
            string error=launchError ?? (issue!=null ? issue.Message : null);
            if(!inactive || issueChanged || ((Connected || closeState=="closed" || documentEnded || error!=null) && DateTime.UtcNow>=refresh)) {
                var meta=new {type="frame",inactive=true,seq=++seq,applied=lastInput,documentEnded=documentEnded,
                    endedSession=documentEnded && !NativeDocument ? req.session : null,launchError=error,closeRequest=closeRequest,closeState=closeState};
                if(link!=null) link.Write(meta,null); else Write("frame.json",meta);
                inactive=true; refresh=DateTime.UtcNow.AddSeconds(2);
            }
        }
        public void Close() {
            FinishExcelOpen();
            Release();
            if(!Directory.Exists(dir)) return;
            Write("frame.json",new {inactive=true,seq=++seq});
            File.Delete(Path.Combine(dir,"clipboard.json"));
            foreach(var path in Directory.GetFiles(dir,"*.jpg").Concat(Directory.GetFiles(dir,"*.png"))) {
                long number;
                if(Int64.TryParse(Path.GetFileNameWithoutExtension(path),out number)) File.Delete(path);
            }
            string input=Path.Combine(dir,"input");
            if(Directory.Exists(input)) foreach(var path in Directory.GetFiles(input,"*.json")) {
                long number;
                if(Int64.TryParse(Path.GetFileNameWithoutExtension(path),out number)) File.Delete(path);
            }
        }
        void Release(bool preservePointerCopy=false) {
            lock(inputLock) {
                if(!preservePointerCopy) {
                    nativeCopies.Cancel(pointerClipboardId);
                    pointerClipboardId=null;
                }
                foreach(var k in pressed) Native.Key(k,false); pressed.Clear();
                foreach(var b in buttons.Keys) Native.Mouse(b=="right"?16u:4u,0); buttons.Clear();
            }
        }
        void ProcessInputs() {
            var current=link;
            if(current==null || drainLegacy) {
                // Drain the old queue once at handover before later socket sequence numbers.
                string[] files=Directory.GetFiles(Path.Combine(dir,"input"),"*.json");
                Array.Sort(files,StringComparer.Ordinal);
                foreach(string file in files) {
                    long index;
                    if(!Int64.TryParse(Path.GetFileNameWithoutExtension(file),out index)) continue;
                    if(index>lastInput) ApplyInput(index,json.Deserialize<InputBatch>(File.ReadAllText(file)));
                    File.Delete(file);
                }
                drainLegacy=false;
            }
            if(current!=null) foreach(var batch in current.Drain()) ApplyInput(batch.inputSeq,batch);
            PollPointerClipboard();
        }
        // A click on the application's Copy menu changes the guest clipboard without a
        // keyboard copy request. Only observe a short interval after a click
        // delivered to this document, and only accept data owned by that app.
        void ArmPointerClipboard(string id,bool direct) {
            pointerClipboardId=null;
            Guid parsed;
            if(displayed!=main || !Guid.TryParseExact(id,"D",out parsed)) return;
            ObserveNativeCopy();
            pointerClipboardWindow=main;
            pointerClipboardDirect=direct;
            pointerClipboardUntil=DateTime.UtcNow.AddSeconds(2);
            pointerClipboardId=id;
            nativeCopies.Watch(id,main,Native.Pid(main),Native.GetClipboardSequenceNumber(),pointerClipboardUntil,layout.Layers.Count>1);
        }
        void PollPointerClipboard() {
            if(pointerClipboardId==null) return;
            if(main!=pointerClipboardWindow || displayed!=main || DateTime.UtcNow>pointerClipboardUntil) {
                pointerClipboardId=null;
                return;
            }
            if(TryPublishClipboard(pointerClipboardId,pointerClipboardWindow,pointerClipboardDirect,true))
                pointerClipboardId=null;
        }
        static readonly object inputLock=new object();
        void ApplyInput(long index,InputBatch batch) {
            if(batch==null || index<=lastInput) return;
            lastInput=index; recentInput=DateTime.UtcNow.AddMilliseconds(1100);
            Viewport target=batch.viewport;
            if(target!=null && target.session==req.session && target.width>0 && target.width<=16384 &&
                target.height>0 && target.height<=16384 && target.scale100>=0 && target.scale100<=400) requestedViewport=target;
            if(batch.window==null || layout==null) return;
            var source=published.FirstOrDefault(f=>f.Token==batch.window);
            if(batch.closeDocument!=null) { lock(inputLock) RequestClose(batch,source); return; }
            if(batch.events==null) return;
            lock(inputLock) foreach(var e in batch.events) {
                if(e!=null) Dispatch(e,source);
            }
        }
        bool LiveSurface(IntPtr w) {
            if(!layout.Layers.Contains(w)) return false;
            while(w!=displayed) {
                IntPtr parent;
                if(!popupParents.TryGetValue(w,out parent) || !Native.IsWindowVisible(w) || !Native.IsTransient(w)) return false;
                var owner=Native.Owner(w);
                if(owner==IntPtr.Zero ? !Native.SameThread(w,parent) : owner!=parent) return false;
                w=parent;
            }
            return Owned(w) && Native.IsWindowVisible(w);
        }
        bool Focus(bool passive) {
            var fg=Native.GetForegroundWindow();
            if(LiveSurface(fg) && Native.IsWindowEnabled(fg)) return true;
            if(passive || Owned(fg) || !Owned(displayed) || !Native.IsWindowEnabled(displayed)) return false;
            // Snapshot a source viewer's copy before a different document takes focus.
            lock(inputLock) {
                ObserveNativeCopy();
                // The source app handles the injected shortcut/menu click on its
                // own UI thread. Give a just-issued command time to take effect.
                while(nativeCopies.AwaitingFocusChange(fg,DateTime.UtcNow) && Native.GetForegroundWindow()==fg) {
                    Thread.Sleep(8); ObserveNativeCopy();
                }
                nativeCopies.LeaveForeground(fg);
            }
            Native.SetForegroundWindow(displayed);
            if(Native.GetForegroundWindow()!=displayed && fg!=IntPtr.Zero) {
                uint other; uint foregroundThread=Native.GetWindowThreadProcessId(fg,out other);
                uint thread=Native.GetCurrentThreadId();
                if(Native.AttachThreadInput(thread,foregroundThread,true)) {
                    try { Native.SetForegroundWindow(displayed); }
                    finally { Native.AttachThreadInput(thread,foregroundThread,false); }
                }
            }
            return Native.GetForegroundWindow()==displayed;
        }
        bool PointerStillHits(Native.Pt screen,IntPtr root) {
            return Native.Root(Native.WindowFromPoint(screen))==root && LiveSurface(root) &&
                Native.Bounds(root)==layout.Rectangles[root];
        }
        void Dispatch(ViewEvent e,FrameLayout source) {
            bool awaitingNativePaste=e.type=="paste" && e.clip==null;
            if(!awaitingNativePaste && (e.type!="mouse" || e.action=="down")) nativeCopies.NewInput();
            if(pointerClipboardId!=null && (e.type!="mouse" || e.action=="down")) {
                ObserveNativeCopy();
                nativeCopies.Cancel(pointerClipboardId);
                pointerClipboardId=null;
            }
            // Always balance events actually pressed by this session, including
            // after their originating frame has fallen out of the history.
            if(e.type=="key" && !e.down) {
                if(pressed.Remove(e.vk)) Native.Key(e.vk,false);
                return;
            }
            if(e.type=="mouse" && e.action=="up") {
                IntPtr held;
                if(e.button==null || !buttons.TryGetValue(e.button,out held)) return;
                if(pointerClipboardId!=null && e.clip==pointerClipboardId && e.button=="left")
                    pointerClipboardUntil=DateTime.UtcNow.AddSeconds(2);
                Native.Pt end; IntPtr root;
                if(e.shift && e.button=="left" && source!=null && LiveSurface(Native.GetForegroundWindow()) &&
                   source.TryPointerTarget(layout,e.x,e.y,out end,out root) && root==held && PointerStillHits(end,root))
                    Native.ShiftPointer(end,4);
                else Native.Mouse(e.button=="right"?16u:4u,0);
                buttons.Remove(e.button);
                return;
            }
            if(source==null) return;
            bool stale=source.Token!=layout.Token;
            if(e.type=="mouse" || e.type=="scroll" || e.type=="hscroll" || e.type=="zoom") {
                IntPtr root; Native.Pt screen;
                if(!source.TryPointerTarget(layout,e.x,e.y,out screen,out root)) return;
                if(!Focus(stale || (e.action=="move" && buttons.Count==0))) return;
                nativeCopies.FocusInput(e,req.session,buttons.Count>0);
                if(!PointerStillHits(screen,root)) return;
                if(e.type=="zoom" && (req.family=="hwp" || root!=main || displayed!=main || e.delta==0 ||
                    e.delta < -600 || e.delta > 600 || e.delta%120!=0)) return;
                if(e.action=="down" && e.button=="left") {
                    ArmNewDocument();
                    ArmPointerClipboard(e.clip,e.directClip);
                }
                pointerRoot=root; lastPointer=DateTime.UtcNow;
                bool shiftPointer=e.type=="mouse" && e.shift && e.button=="left" &&
                    (e.action=="down" || (e.action=="move" && buttons.ContainsKey("left")));
                if(shiftPointer) Native.ShiftPointer(screen,e.action=="down"?2u:0u);
                else Native.SetCursorPos(screen.x,screen.y);
                if(e.type=="scroll") Native.Mouse(0x0800,e.delta);
                else if(e.type=="hscroll") Native.Mouse(0x1000,e.delta);
                else if(e.type=="zoom") Native.ZoomWheel(e.delta);
                else if(e.action=="down" && (e.button=="left" || e.button=="right")) {
                    if(!shiftPointer) Native.Mouse(e.button=="right"?8u:2u,0);
                    buttons[e.button]=root;
                }
                return;
            }
            if(stale && !source.Layers.SequenceEqual(layout.Layers)) return;
            // A paste can reach this worker before Ctrl+C reaches the source
            // worker. Leave the foreground alone until the requested copy exists.
            if(awaitingNativePaste) {
                Guid id;
                if(Guid.TryParseExact(e.origin,"D",out id) && WaitForNativeCopy(e) && Focus(stale))
                    PasteNativeCopy(e.origin);
                return;
            }
            if(!Focus(stale)) return;
            nativeCopies.FocusInput(e,req.session);
            if(e.type=="key" && e.down && e.vk>=1 && e.vk<=254 && e.vk!=91 && e.vk!=92) {
                if((e.vk==78 && (pressed.Contains(18) || pressed.Contains(17))) || e.vk==13 || e.vk==32) ArmNewDocument();
                lastKeyboard=DateTime.UtcNow; Native.Key(e.vk,true); pressed.Add(e.vk);
            } else if(e.type=="text" && e.text!=null) {
                Native.Text(e.text);
            } else if(e.type=="paste" || e.type=="dropImage") {
                pendingCopy=null;
                PasteClipboard(e,source,stale);
            } else if(e.type=="copy") {
                CopyClipboard(e);
            }
        }

        string pendingCopy;
        IntPtr copyWindow;
        bool keyboardClipboardDirect;
        readonly Stopwatch copyWait=new Stopwatch();

        sealed class ClipboardReply {
            public string Path;
            public Dictionary<string,object> Header;
            public byte[] Packet;
        }
        static readonly NativeClipboardCopies nativeCopies=new NativeClipboardCopies();

        // The gesture must have been delivered to the clipboard owner's application
        // while that exact document was in front. All calls use inputLock.
        static void ObserveNativeCopy() {
            if(!nativeCopies.Watching) return;
            var foreground=Native.GetForegroundWindow();
            uint sequence=Native.GetClipboardSequenceNumber();
            var owner=Native.GetClipboardOwner();
            if(owner!=IntPtr.Zero && Native.CountClipboardFormats()>0 &&
                sequence==Native.GetClipboardSequenceNumber() && foreground==Native.GetForegroundWindow())
                nativeCopies.Observe(foreground,owner,Native.Pid(owner),sequence,DateTime.UtcNow,Native.LastInputTime());
        }
        static bool CurrentNativeCopy(string id) {
            if(!nativeCopies.Confirmed(id)) return false;
            uint before=Native.GetClipboardSequenceNumber();
            return nativeCopies.Matches(id,before,Native.GetClipboardOwner()) && before==Native.GetClipboardSequenceNumber();
        }
        bool WaitForNativeCopy(ViewEvent paste) {
            var wait=Stopwatch.StartNew();
            int timeout;
            var intent=nativeCopies.BeginPaste(paste,req.session,out timeout);
            try {
                while(!stopping && nativeCopies.WaitingPaste==intent && wait.ElapsedMilliseconds<timeout) {
                    ObserveNativeCopy();
                    if(CurrentNativeCopy(paste.origin)) return true;
                    if(nativeCopies.Abandoned(paste.origin) ||
                        (nativeCopies.Confirmed(paste.origin) && !nativeCopies.MayVerifyRender(paste.origin,ClipboardSample.Read()))) return false;
                    // Release the shared input lock so the source can dispatch Ctrl+C.
                    Monitor.Wait(inputLock,15);
                }
                return false;
            } finally {
                nativeCopies.EndPaste(paste);
            }
        }
        bool PasteNativeCopy(string id) {
            if(!LiveSurface(Native.GetForegroundWindow()) || !CurrentNativeCopy(id)) return false;
            nativeCopies.NewInput();
            Native.Key(17,true); Native.Key(86,true); Native.Key(86,false); Native.Key(17,false);
            return true;
        }
        ClipboardReply lastDirectCopy;
        DateTime recoverClipboardUntil;

        void PublishClipboardFile(ClipboardReply reply) {
            if(reply.Packet!=null) OfficeClipboard.WritePacket(reply.Path,reply.Packet);
            var socket=link;
            if(socket!=null && socket.Open && socket.TryWriteClipboard(reply.Header,null)) return;
            // The atomically committed packet is sufficient for clients polling
            // their own UUID if the metadata write races a disconnection.
            try { Write("clipboard.json",reply.Header); } catch(IOException) { }
        }
        void RecoverDirectClipboard() {
            if(lastDirectCopy==null) return;
            if(DateTime.UtcNow>=recoverClipboardUntil) lastDirectCopy=null;
            else if(!Connected) {
                PublishClipboardFile(lastDirectCopy);
                lastDirectCopy=null;
            }
        }
        bool TryPublishClipboard(string id,IntPtr expectedWindow,bool direct,bool pointerGesture=false) {
            if(expectedWindow==IntPtr.Zero || displayed!=expectedWindow) return false;
            ClipboardSample before;
            lock(inputLock) {
                ObserveNativeCopy();
                before=ClipboardSample.Read();
                if(!nativeCopies.CanRead(id,before)) {
                    if(!LiveSurface(Native.GetForegroundWindow())) nativeCopies.Cancel(id);
                    return false;
                }
            }
            byte[] packet=null;
            bool complete=false;
            try {
                var clipboard=Clipboard.GetDataObject();
                if(clipboard!=null) {
                    var content=OfficeClipboard.Capture(clipboard);
                    if(content!=null) packet=content.Packet();
                    complete=true;
                }
            } catch(ExternalException) { } // Office may still be rendering.
              catch(InvalidDataException) { complete=true; } // Over the wire limit; preserve the native object.
            lock(inputLock) { if(!nativeCopies.FinishRead(id,before,ClipboardSample.Read(),complete)) return false; }
            string path=OfficeClipboard.Location(dir,"out",id);
            if(path==null) return false;
            var response=new Dictionary<string,object> {{"type","clipboard"},{"seq",++seq},{"clip",id}};
            if(pointerGesture) response.Add("gesture",id);
            if(packet==null) response.Add("nativeOnly",true);
            var reply=new ClipboardReply { Path=path, Header=response, Packet=packet };
            lastDirectCopy=null;
            var socket=link;
            if(direct && socket!=null && socket.Open) {
                if(packet!=null) response.Add("directClip",true);
                bool sent=socket.TryWriteClipboard(response,reply.Packet);
                response.Remove("directClip");
                if(sent) {
                    // A successful send can still be queued in TCP when the
                    // peer disconnects. Recover this request without another Ctrl+C.
                    lastDirectCopy=reply;
                    recoverClipboardUntil=DateTime.UtcNow.AddSeconds(pointerGesture ? 5 : 12);
                    return true;
                }
            }
            PublishClipboardFile(reply);
            return true;
        }
        void PollClipboardCopy() {
            if(pendingCopy==null) return;
            if(copyWait.ElapsedMilliseconds>=5000 || copyWindow!=displayed ||
               TryPublishClipboard(pendingCopy,copyWindow,keyboardClipboardDirect)) pendingCopy=null;
        }
        void CopyClipboard(ViewEvent e) {
            ObserveNativeCopy();
            uint old=Native.GetClipboardSequenceNumber();
            Native.Key(17,true); Native.Key(67,true); Native.Key(67,false); Native.Key(17,false);
            if(OfficeClipboard.Location(dir,"out",e.clip)!=null) {
                pendingCopy=e.clip; copyWindow=displayed; copyWait.Restart();
                nativeCopies.Watch(e.clip,copyWindow,Native.Pid(copyWindow),old,DateTime.UtcNow.AddSeconds(5),true);
                keyboardClipboardDirect=e.directClip;
                return;
            }
            for(int n=0;n<50;n++) {
                Thread.Sleep(20);
                uint current=Native.GetClipboardSequenceNumber();
                if(current==old || Native.GetForegroundWindow()!=displayed) continue;
                var legacy=new {type="clipboard",seq=++seq,text=Clipboard.GetText()};
                if(link!=null) link.Write(legacy,null); else Write("clipboard.json",legacy);
                return;
            }
        }
        void PasteClipboard(ViewEvent e,FrameLayout source,bool stale) {
            string path=OfficeClipboard.Location(dir,"in",e.clip);
            if(path==null) return;
            try {
                bool drop=e.type=="dropImage";
                if(!drop && PasteNativeCopy(e.origin)) return;
                OfficeClipboard content=null;
                // The direct command can arrive before Windows' shared drive sees the new file.
                for(int attempt=0;attempt<8;attempt++) {
                    try { content=OfficeClipboard.Read(path); break; }
                    catch(FileNotFoundException) {
                        if(attempt==7 || !LiveSurface(Native.GetForegroundWindow())) return;
                        Thread.Sleep(40);
                    }
                }
                if(content==null || !Focus(stale)) return;
                IntPtr root=IntPtr.Zero; Native.Pt pt=new Native.Pt();
                if(drop && (displayed!=main || !source.TryPointerTarget(layout,e.x,e.y,out pt,out root) ||
                    root!=main || !PointerStillHits(pt,root))) return;
                if(!content.Install(drop) || !LiveSurface(Native.GetForegroundWindow())) return;
                if(drop) {
                    if(!PointerStillHits(pt,root)) return;
                    Native.SetCursorPos(pt.x,pt.y); Native.Mouse(2u,0); Native.Mouse(4u,0);
                }
                Native.Key(17,true); Native.Key(86,true); Native.Key(86,false); Native.Key(17,false);
            } finally { File.Delete(path); }
        }
    }

    internal sealed class ViewerPresence {
        string previous;
        long changedAt;
        bool observed;

        public string EndpointFile;
        public bool Closed { get; private set; }
        public bool IsLive(string directory,long now) {
            // WebDAV may serve a stale timestamp for a file which the Mac replaced in place.
            // Enumerate unique pulse names in the same way as the immutable input queue.
            if(Closed) return false; // Explicitly closed session UUIDs will never be reused.
            string pulse=null;
            string endpointFile=null;
            bool legacy=false;
            foreach(string file in Directory.GetFiles(directory)) {
                string name=Path.GetFileName(file);
                if(name=="closed") { Closed=true; observed=false; previous=null; return false; }
                if(name=="heartbeat") legacy=true;
                int port;
                if(name.StartsWith("direct-",StringComparison.Ordinal) && name.EndsWith(".json",StringComparison.Ordinal) &&
                   Int32.TryParse(name.Substring(7,name.Length-12),out port) && port>=1024 && port<=65535) endpointFile=file;
                if(name.StartsWith("alive-",StringComparison.Ordinal) && name.EndsWith(".pulse",StringComparison.Ordinal) &&
                   String.CompareOrdinal(name,pulse)>0) pulse=name;
            }
            EndpointFile=endpointFile;
            if(pulse==null && legacy) {
                DateTime stamp=File.GetLastWriteTimeUtc(Path.Combine(directory,"heartbeat"));
                pulse="legacy:"+stamp.Ticks;
                // A legacy viewer has no rotating token; retain its old initial freshness check.
                if(previous==null && stamp>DateTime.UtcNow.AddSeconds(-45)) observed=true;
            }
            if(pulse!=null && pulse!=previous) {
                // Wait for a second pulse on discovery; a viewer that crashed leaves its last pulse behind.
                if(previous!=null) observed=true;
                previous=pulse;
                changedAt=now;
            }
            return observed && now-changedAt<90000;
        }
    }

    public static class WindowService {
        public static void Run(string share,string local) {
            Native.SetProcessDPIAware();
            Native.SetThreadDpiAwarenessContext(new IntPtr(-4)); // Per-monitor v2: resize, capture and hit-test in physical pixels.
            string root=Path.Combine(share,"Parallex View");
            var sessions=new Dictionary<string,Session>();
            var presence=new Dictionary<string,ViewerPresence>();
            var live=new HashSet<string>();
            var endpoints=new Dictionary<string,string>();
            var elapsed=Stopwatch.StartNew();
            DateTime scan=DateTime.MinValue;
            while(true) {
                try {
                    if(DateTime.UtcNow>=scan) {
                        live.Clear();
                        var found=new HashSet<string>();
                        if(Directory.Exists(root)) foreach(var dir in Directory.GetDirectories(root)) {
                            Guid id;
                            if(!Guid.TryParseExact(Path.GetFileName(dir),"D",out id)) continue;
                            found.Add(dir);
                            ViewerPresence viewer;
                            if(!presence.TryGetValue(dir,out viewer)) presence[dir]=viewer=new ViewerPresence();
                            Session session;
                            sessions.TryGetValue(dir,out session);
                            if(session!=null && session.Ended) {
                                sessions.Remove(dir); endpoints.Remove(dir); session=null;
                            }
                            // An authenticated live TCP session is sufficient evidence of presence.
                            if(session!=null && session.Connected) { live.Add(dir); continue; }
                            if(!viewer.IsLive(dir,elapsed.ElapsedMilliseconds)) continue;
                            live.Add(dir);
                            if(session==null && File.Exists(Path.Combine(dir,"request.json"))) {
                                session=new Session(dir); sessions.Add(dir,session); session.Start(local);
                            }
                            string oldEndpoint;
                            endpoints.TryGetValue(dir,out oldEndpoint);
                            if(session!=null && viewer.EndpointFile!=oldEndpoint) {
                                var ep=viewer.EndpointFile==null?null:new JavaScriptSerializer().Deserialize<DirectEndpoint>(File.ReadAllText(viewer.EndpointFile));
                                session.SetEndpoint(ep);
                                endpoints[dir]=viewer.EndpointFile;
                            }
                        }
                        foreach(var dir in presence.Keys.Where(k=>!found.Contains(k)).ToArray()) presence.Remove(dir);
                        foreach(var dir in sessions.Keys.Where(k=>!live.Contains(k)).ToArray()) {
                            sessions[dir].Stop();
                            if(sessions[dir].Ended) { sessions.Remove(dir); endpoints.Remove(dir); }
                        }
                        scan=DateTime.UtcNow.AddSeconds(1);
                    }
                } catch(Exception e) { Log(local,e); }
                Thread.Sleep(350);
            }
        }
        internal static void Log(string local,Exception e) {
            try { File.WriteAllText(Path.Combine(local,"window-error.txt"),e.ToString()); } catch(IOException) {}
        }
    }
}
