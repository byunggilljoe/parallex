// Windows PowerShell: Add-Type -Path windows/WindowView.cs,tests/OfficeClipboard.cs -ReferencedAssemblies System.Drawing,System.Windows.Forms,System.Web.Extensions,System.Core
// [Parallex.OfficeClipboardChecks]::Run()
using System;
using System.Drawing;
using System.Drawing.Imaging;
using System.IO;
using System.Linq;
using FORMATETC=System.Runtime.InteropServices.ComTypes.FORMATETC;
using STGMEDIUM=System.Runtime.InteropServices.ComTypes.STGMEDIUM;
using System.Net;
using System.Text;
using System.Windows.Forms;

namespace Parallex {
    public static class OfficeClipboardChecks {
        static byte[] Packet(byte kind,byte[] text,byte[] native) {
            using(var s=new MemoryStream()) {
                s.Write(new byte[]{80,88,67,49,kind},0,5);
                foreach(int n in new[]{text.Length,native.Length})
                    s.Write(new byte[]{(byte)(n>>24),(byte)(n>>16),(byte)(n>>8),(byte)n},0,4);
                s.Write(text,0,text.Length); s.Write(native,0,native.Length); return s.ToArray();
            }
        }
        static void PictureSelection(byte[] rtf) {
            byte[] png;
            using(var bitmap=new Bitmap(37,29)) using(var stream=new MemoryStream()) {
                bitmap.SetPixel(3,2,Color.DarkRed);
                bitmap.Save(stream,ImageFormat.Png); png=stream.ToArray();
            }
            // Build private data objects only; never read or change the user's clipboard.
            var item=new DataObject();
            item.SetData(DataFormats.Rtf,false,new MemoryStream(rtf));
            item.SetData("PNG",false,new MemoryStream(png));
            foreach(var marker in new[]{"\uFFFC\n","\r\n","\u0001\0"}) {
                item.SetData(DataFormats.UnicodeText,false,marker);
                if(!OfficeClipboard.Capture(item).Packet().SequenceEqual(Packet(3,new byte[0],png)))
                    throw new Exception("Picture selection was masked by a text placeholder.");
            }
            item.SetData(DataFormats.UnicodeText,false,"actual paragraph");
            if(!OfficeClipboard.Capture(item).Packet().SequenceEqual(Packet(1,Encoding.UTF8.GetBytes("actual paragraph"),rtf)))
                throw new Exception("Formatted paragraph was replaced with a picture.");
            var dib=new DataObject();
            byte[] bytes;
            using(var bitmap=new Bitmap(9,7)) {
                dib.SetImage(bitmap);
                dib.SetData(DataFormats.Rtf,false,new MemoryStream(rtf));
                dib.SetData(DataFormats.UnicodeText,false,"\uFFFC\n");
                bytes=OfficeClipboard.Capture(dib).Packet();
            }
            if(bytes[4]!=3 || bytes[8]!=0) throw new Exception("Windows bitmap was not exported as an image.");
            using(var stream=new MemoryStream(bytes,13,bytes.Length-13)) using(var image=Image.FromStream(stream))
                if(image.Width!=9 || image.Height!=7) throw new Exception("Incorrect Windows bitmap dimensions.");
        }
        static void DirectFrame() {
            var native=new byte[24*1024*1024];
            for(int i=0;i<native.Length;i+=1711) native[i]=(byte)(i%251);
            var packet=Packet(1,new byte[0],native);
            var json=Encoding.UTF8.GetBytes("{\"type\":\"clipboard\",\"directClip\":true}");
            using(var output=new MemoryStream(8+json.Length+packet.Length)) {
                WindowLink.WriteMessage(output,json,packet);
                output.Position=0;
                using(var reader=new BinaryReader(output)) {
                    if(IPAddress.NetworkToHostOrder(reader.ReadInt32())!=json.Length ||
                       !json.SequenceEqual(reader.ReadBytes(json.Length)) ||
                       IPAddress.NetworkToHostOrder(reader.ReadInt32())!=packet.Length ||
                       !packet.SequenceEqual(reader.ReadBytes(packet.Length)) || output.Position!=output.Length)
                        throw new Exception("Clipboard socket framing did not preserve a full-size binary packet.");
                }
            }
        }
        static void ExcelCellSelection() {
            const string table="<table><tr><td>값</td><td>2</td></tr></table>";
            var html=Encoding.UTF8.GetBytes("<html><!--StartFragment-->"+table+"<!--EndFragment--></html>");
            foreach(var text in new[]{"값\t2\r\n","\t\r\n"}) {
                var cells=new DataObject();
                cells.SetData("Biff12",false,new MemoryStream(new byte[]{1}));
                cells.SetData(DataFormats.Html,false,new MemoryStream(html));
                cells.SetData(DataFormats.UnicodeText,false,text);
                using(var bitmap=new Bitmap(9,7)) {
                    cells.SetImage(bitmap);
                    if(!OfficeClipboard.Capture(cells).Packet().SequenceEqual(Packet(2,Encoding.UTF8.GetBytes(text),Encoding.UTF8.GetBytes(table))))
                        throw new Exception("Excel range lost table/text to its bitmap preview.");
                }
            }
        }
        // A remote Office IDataObject can offer the original UTF-8 HGLOBAL
        // beside a WinForms string decoded through the system ANSI code page.
        sealed class NativeExcelHTML : DataObject,System.Runtime.InteropServices.ComTypes.IDataObject {
            readonly DataObject raw=new DataObject();
            readonly string converted;
            internal NativeExcelHTML(string text,byte[] html) {
                SetData("Biff12",false,new MemoryStream(new byte[]{1}));
                SetData(DataFormats.UnicodeText,false,text);
                raw.SetData(DataFormats.Html,false,new MemoryStream(html));
                converted=Encoding.GetEncoding(1252).GetString(html);
            }
            public override object GetData(string format,bool autoConvert) {
                return format==DataFormats.Html ? converted : base.GetData(format,autoConvert);
            }
            int System.Runtime.InteropServices.ComTypes.IDataObject.QueryGetData(ref FORMATETC format) {
                return ((System.Runtime.InteropServices.ComTypes.IDataObject)raw).QueryGetData(ref format);
            }
            void System.Runtime.InteropServices.ComTypes.IDataObject.GetData(ref FORMATETC format,out STGMEDIUM medium) {
                ((System.Runtime.InteropServices.ComTypes.IDataObject)raw).GetData(ref format,out medium);
            }
        }
        static void NativeExcelUtf8Selection() {
            const string marker="월간 매출 한글 471982";
            const string header="Version:1.0\r\nStartHTML:{0:D10}\r\nEndHTML:{1:D10}\r\nStartFragment:{2:D10}\r\nEndFragment:{3:D10}\r\n";
            const string prefix="<html><head><style>.xl65{color:#A03376;font-weight:700}</style></head><body>선택 밖<table><!--StartFragment-->";
            const string suffix="<!--EndFragment--></table>표 바깥 내용</body></html>";
            string fragment="<tr><td class=xl65>"+marker+"</td></tr>";
            int start=String.Format(header,0,0,0,0).Length,from=start+Encoding.UTF8.GetByteCount(prefix);
            int to=from+Encoding.UTF8.GetByteCount(fragment),end=to+Encoding.UTF8.GetByteCount(suffix);
            byte[] html=Encoding.UTF8.GetBytes(String.Format(header,start,end,from,to)+prefix+fragment+suffix+"\0");
            var cell=new NativeExcelHTML(marker,html);
            string expected="<table><tr><td style=\"color:#A03376;font-weight:700\">"+marker+"</td></tr></table>";
            if(!OfficeClipboard.Capture(cell).Packet().SequenceEqual(Packet(2,Encoding.UTF8.GetBytes(marker),Encoding.UTF8.GetBytes(expected))))
                throw new Exception("Excel clipboard offsets or Korean UTF-8 cell contents changed during capture.");
        }
        public static byte[] StyledExcelSelection() {
            string source="<html><head><style>.xl65{font-weight:700;color:#a03376;background-image:url(file:///private)}"+
                ".xl99{color:#010203}</style><link href='https://private.example/secret'></head><body><table>"+
                "<tr><td>unselected-cell</td></tr><!--StartFragment--><tr><td class=xl65>"+
                "<a href='file:///private'>PXofficeRich471982</a><img src='file:///private'><script>unselected-script</script>"+
                "</td></tr><!--EndFragment--></table></body></html>";
            var cells=new DataObject(); cells.SetData("Biff8",false,new MemoryStream(new byte[]{1}));
            cells.SetData(DataFormats.UnicodeText,false,"PXofficeRich471982");
            cells.SetData(DataFormats.Html,false,new MemoryStream(Encoding.UTF8.GetBytes(source)));
            byte[] wire=OfficeClipboard.Capture(cells).Packet();
            int offset=13+Encoding.UTF8.GetByteCount("PXofficeRich471982");
            byte[] html=wire.Skip(offset).ToArray();
            if(wire[4]!=2 || Encoding.UTF8.GetString(html)!="<table><tr><td style=\"font-weight:700;color:#a03376\">PXofficeRich471982</td></tr></table>")
                throw new Exception("Excel cell formatting, selection boundary or external resource isolation failed.");
            return html;
        }
        public static void Run() {
            string dir=Path.Combine(Path.GetTempPath(),"ParallexClip-"+Guid.NewGuid().ToString("D"));
            Directory.CreateDirectory(dir);
            try {
                string id=Guid.NewGuid().ToString("D");
                string input=OfficeClipboard.Location(dir,"in",id), output=OfficeClipboard.Location(dir,"out",id);
                if(OfficeClipboard.Location(dir,"in",@"..\test")!=null) throw new Exception("Accepted an invalid identifier.");
                byte[] plain=Encoding.UTF8.GetBytes("한글 문단"), rtf=Encoding.ASCII.GetBytes(@"{\rtf1\ansi\b Test}");
                PictureSelection(rtf);
                ExcelCellSelection();
                StyledExcelSelection();
                NativeExcelUtf8Selection();
                DirectFrame();
                foreach(var p in new[]{Packet(0,plain,new byte[0]),Packet(1,plain,rtf),
                        Packet(2,plain,Encoding.UTF8.GetBytes("<b>한글</b>"))}) {
                    File.WriteAllBytes(input,p);
                    var item=OfficeClipboard.Read(input);
                    if(item==null) throw new Exception("Rejected a supported format.");
                    var wire=item.Packet();
                    if(!wire.SequenceEqual(p)) throw new Exception("Socket payload differs from the PXC1 encoding.");
                    OfficeClipboard.WritePacket(output,wire);
                    if(!File.ReadAllBytes(output).SequenceEqual(p)) throw new Exception("Roundtrip changed bytes.");
                    File.Delete(output);
                }
                var truncated=Packet(1,plain,rtf);
                File.WriteAllBytes(input,truncated.Take(truncated.Length-1).ToArray());
                if(OfficeClipboard.Read(input)!=null) throw new Exception("Accepted a partial transfer.");
                File.WriteAllBytes(input,Packet(3,new byte[0],plain));
                if(OfficeClipboard.Read(input)!=null) throw new Exception("Accepted a malformed image.");
                using(var s=File.OpenWrite(input)) s.SetLength(24L*1024*1024+14);
                if(OfficeClipboard.Read(input)!=null) throw new Exception("Accepted an oversized transfer.");
                Console.WriteLine("Clipboard direct binary framing, picture selections, formatted text, transfer bounds and session identifiers passed.");
            } finally { Directory.Delete(dir,true); }
        }
    }
}
