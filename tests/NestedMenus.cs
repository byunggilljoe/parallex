// Windows PowerShell, from the repository root:
// Add-Type -Path windows/WindowView.cs,tests/NestedMenus.cs -ReferencedAssemblies System.Drawing,System.Windows.Forms,System.Web.Extensions,System.Core
// [Parallex.NestedMenus]::Run()
using System;
using System.Collections.Generic;
using System.ComponentModel;
using System.Drawing;
using System.IO;
using System.Linq;
using System.Reflection;
using System.Runtime.InteropServices;
using System.Threading;

namespace Parallex {
    public static class NestedMenus {
        [DllImport("user32", CharSet=CharSet.Unicode, SetLastError=true)]
        static extern IntPtr CreateDesktop(string name, IntPtr device, IntPtr mode, uint flags, uint access, IntPtr security);
        [DllImport("user32", SetLastError=true)] static extern bool SetThreadDesktop(IntPtr desktop);
        [DllImport("user32")] static extern bool CloseDesktop(IntPtr desktop);
        [DllImport("user32", CharSet=CharSet.Unicode, SetLastError=true)]
        static extern IntPtr CreateWindowEx(uint ex, string cls, string name, uint style, int x, int y,
            int width, int height, IntPtr owner, IntPtr menu, IntPtr instance, IntPtr param);
        [DllImport("user32")] static extern bool ShowWindow(IntPtr w, int command);
        [DllImport("user32")] static extern bool EnableWindow(IntPtr w, bool enable);
        [DllImport("user32", CharSet=CharSet.Unicode)] static extern bool SetWindowText(IntPtr w,string title);
        [DllImport("user32")] static extern bool DestroyWindow(IntPtr w);

        static IntPtr Window(string name, IntPtr owner, bool popup) {
            const uint visible=0x10000000, overlappedWindow=0x00cf0000, popupWindow=0x80000000;
            const uint toolWindow=0x80, noActivate=0x08000000;
            var w=CreateWindowEx(popup ? toolWindow|noActivate : 0, "STATIC",name,
                visible|(popup ? popupWindow : overlappedWindow), 10,10,200,120,
                owner,IntPtr.Zero,IntPtr.Zero,IntPtr.Zero);
            if(w==IntPtr.Zero) throw new Win32Exception();
            return w;
        }

        static void Expect(Session session, string label, IntPtr active, params IntPtr[] expected) {
            var actual=session.ResolveLayers(Native.Visible(),active);
            if(!actual.SequenceEqual(expected))
                throw new Exception(label+" expected "+String.Join(", ",expected.Select(Native.Title))+
                    " but saw "+String.Join(", ",actual.Select(Native.Title)));
        }

        static void Exercise(string directory) {
            var session=new Session(directory);
            var main=Window("Document A",IntPtr.Zero,false);
            typeof(Session).GetField("main",BindingFlags.Instance|BindingFlags.NonPublic).SetValue(session,main);
            var second=Window("Document B",IntPtr.Zero,false);
            Window("B menu",second,true);
            Window("Unrelated tooltip",IntPtr.Zero,true);
            Expect(session,"sibling document and ownerless window",main,main);

            var dialog=Window("Dialog A",main,false);
            EnableWindow(main,false);
            var menu=Window("Dropdown",dialog,true);
            var child=Window("Submenu",menu,true);
            var leaf=Window("Leaf",child,true);
            Expect(session,"nested dropdown",dialog,dialog,menu,child,leaf);
            Expect(session,"focus in the innermost popup",leaf,dialog,menu,child,leaf);
            Expect(session,"another document takes focus",second,dialog,menu,child,leaf);
            ShowWindow(leaf,0);
            Expect(session,"dismiss leaf",dialog,dialog,menu,child);
            ShowWindow(child,0);
            ShowWindow(menu,0);
            Expect(session,"dismiss list",dialog,dialog);
            var secondDialog=Window("Child dialog",dialog,false);
            EnableWindow(dialog,false);
            var palette=Window("Palette",secondDialog,true);
            Expect(session,"dialog within dialog",secondDialog,secondDialog,palette);
            Expect(session,"background document with nested modal",second,secondDialog,palette);
            ShowWindow(palette,0);
            ShowWindow(secondDialog,0);
            EnableWindow(dialog,true);
            Expect(session,"return to the outer dialog",dialog,dialog);
            ShowWindow(dialog,0);
            EnableWindow(main,true);
            var ribbon=Window("Ribbon popup",main,true);
            Expect(session,"ribbon",main,main,ribbon);
            CloseChecks(directory);
            NewDocumentChecks(directory);
            NewBlankWindowSelection();
            foreach(string initial in new[]{"빈 문서 1",null,"한글 새 문서"})
                LaunchBlankCheck(directory,initial);
            foreach(var office in new[]{
                    new[]{"word","문서3","Document4","Word","Report.docx"},
                    new[]{"excel","통합 문서3","Book4","Excel","Report.xlsx"},
                    new[]{"powerpoint","프레젠테이션3","Presentation4","PowerPoint","Report.pptx"}})
                OfficeChildCheck(directory,office);
        }

        static void NewBlankWindowSelection() {
            var saved=Window(@"열린 문서.hwpx [C:\Docs\] - 한글",IntPtr.Zero,false);
            var otherBlank=Window("빈 문서 1 - 한글",IntPtr.Zero,false);
            var before=Native.Visible();
            var fresh=Window("빈 문서 2 - 한글",IntPtr.Zero,false);
            string id=Guid.NewGuid().ToString("D");
            try {
                if(DocumentWindowBinding.NewBlankName(saved,before,3,3)!=null ||
                   DocumentWindowBinding.NewBlankName(otherBlank,before,3,3)!=null ||
                   DocumentWindowBinding.NewBlankName(fresh,before,3,4)!=null ||
                   DocumentWindowBinding.NewBlankName(fresh,before,3,3)!="빈 문서 2")
                    throw new Exception("Blank launch did not require a fresh HWND and matching Hancom document IDs");
                SetWindowText(fresh,@"동시에 연 문서.hwp [C:\Docs\] - 한글");
                if(DocumentWindowBinding.NewBlankName(fresh,before,3,3)!=null)
                    throw new Exception("A new HWND containing a saved file was accepted as a blank");
                SetWindowText(fresh,"빈 문서 2 - 한글");
                if(!DocumentWindowBinding.Eligible(fresh,otherBlank,before)) throw new Exception("Invalid child discovery test fixture");
                DocumentWindowBinding.Pin(fresh,id,null,"빈 문서 2");
                if(DocumentWindowBinding.Eligible(fresh,otherBlank,before))
                    throw new Exception("A home-launched blank was also claimed as a child");
            } finally {
                File.Delete(DocumentWindowBinding.Record(id));
                DestroyWindow(fresh);
                DestroyWindow(otherBlank);
                DestroyWindow(saved);
            }
        }

        static void LaunchBlankCheck(string parentDir,string initialName) {
            string id=Guid.NewGuid().ToString("D"), dir=Path.Combine(Path.GetDirectoryName(parentDir),id);
            var editor=Window("한글",IntPtr.Zero,false);
            try {
                Directory.CreateDirectory(dir);
                var request=new ViewRequest {session=id,family="hwp",title="한글 새 문서",launchBlank=true};
                File.WriteAllText(Path.Combine(dir,"request.json"),new System.Web.Script.Serialization.JavaScriptSerializer().Serialize(request));
                DocumentWindowBinding.Pin(editor,id,null,initialName);
                var session=new Session(dir);
                var flags=BindingFlags.Instance|BindingFlags.NonPublic;
                var find=typeof(Session).GetMethod("FindMain",flags);
                var ended=typeof(Session).GetField("documentEnded",flags);
                Func<IntPtr> current=()=>(IntPtr)find.Invoke(session,new object[]{Native.Visible()});
                if(current()!=IntPtr.Zero || (bool)ended.GetValue(session))
                    throw new Exception("Initial Hancom loading caption ended a new document");
                SetWindowText(editor,"빈 문서 1 - 한글");
                if(current()!=editor || current()!=editor || (string)typeof(Session).GetField("workingName",flags).GetValue(session)!="빈 문서 1")
                    throw new Exception("The first Hancom blank caption did not replace the menu label");
                SetWindowText(editor,@"첫 저장.hwpx [C:\Docs\] - 한글");
                if(current()!=editor || DocumentWindowBinding.Load(id,null).name!="첫 저장.hwpx")
                    throw new Exception("Saving a new Hancom document lost its pinned identity");
                session=new Session(dir);
                SetWindowText(editor,"빈 문서 1 - 한글");
                if(current()!=IntPtr.Zero || !(bool)ended.GetValue(session))
                    throw new Exception("A restored session followed a replacement blank on the saved document's HWND");
            } finally {
                DestroyWindow(editor);
                File.Delete(DocumentWindowBinding.Record(id));
                if(Directory.Exists(dir)) Directory.Delete(dir,true);
            }
        }

        static void OfficeChildCheck(string parentDir,string[] app) {
            string family=app[0],title=app[1],suffix=" - "+app[3],saved=app[4];
            var parent=Window("Parent"+suffix,IntPtr.Zero,false);
            var before=Native.Visible();
            var child=Window(title+suffix,IntPtr.Zero,false);
            string id=Guid.NewGuid().ToString("D"), parentId=Path.GetFileName(parentDir);
            var childDir=Path.Combine(Path.GetDirectoryName(parentDir),id);
            try {
                if(!DocumentWindowBinding.Eligible(child,parent,before,family) ||
                    DocumentWindowBinding.Name(app[2]+suffix,false,family)!=app[2] ||
                    DocumentWindowBinding.Name(saved+suffix,false,family)!=null ||
                    DocumentWindowBinding.Name(title+" - Another app",false,family)!=null)
                    throw new Exception("Incorrect native blank window detection for "+family);
                DocumentWindowBinding.Pin(child,id,parentId,title,family).Publish(parentDir);
                if(DocumentWindowBinding.Load(id,parentId,"hwp")!=null)
                    throw new Exception("Bound child crossed application families");
                var session=new Session(childDir);
                var flags=BindingFlags.NonPublic|BindingFlags.Instance;
                var find=typeof(Session).GetMethod("FindMain",flags);
                SetWindowText(child,saved+suffix);
                if((IntPtr)find.Invoke(session,new object[]{Native.Visible()})!=child ||
                    (string)typeof(Session).GetField("workingName",flags).GetValue(session)!=saved)
                    throw new Exception("First save lost "+family+" child window");
                SetWindowText(child,app[2]+suffix);
                if((IntPtr)find.Invoke(session,new object[]{Native.Visible()})!=IntPtr.Zero ||
                    !(bool)typeof(Session).GetField("documentEnded",flags).GetValue(session))
                    throw new Exception("Reused document HWND was still bound");
            } finally {
                DestroyWindow(child); DestroyWindow(parent);
                File.Delete(DocumentWindowBinding.Record(id));
                File.Delete(Path.Combine(parentDir,"new-doc-"+id+".json"));
                if(Directory.Exists(childDir)) Directory.Delete(childDir,true);
            }
        }

        static void NewDocumentChecks(string parentDir) {
            string unc=@"\\localhost@9843\DavWWWRoot";
            Func<string,string> drive=path=>path.StartsWith(@"Z:\",StringComparison.OrdinalIgnoreCase)?unc+path.Substring(2):path;
            string filename="문서.hwpx";
            Func<string,string,string> saved=(folder,root)=>DocumentWindowBinding.SharedPath(filename+" ["+folder+"] - 한글",root,drive);
            Func<string,string> office=path=>DocumentWindowBinding.RelativeSharedFile(path,unc,drive);
            if(office("http://localhost:9843/Office%20QA/%ED%95%9C%EA%B8%80.docx")!="Office QA/한글.docx" ||
               office("http://localhost:9843/Office%2FQA/one.docx")!=null ||
               office("http://localhost:9843/Office/%2e%2e/other.docx")!=null ||
               office("http://localhost:9843/Office/one.docx?version=1")!=null ||
               office("http://localhost:9843.example.com/one.docx")!=null || office("Document1")!=null)
                throw new Exception("Office FullName did not require a file inside the mapped shared folder");
            if(saved(@"Z:\작업\",unc)!="작업/"+filename || saved(unc+@"\작업\",@"Z:\")!="작업/"+filename ||
                saved(@"Z:\작업\",unc+@"\작업")!=filename || saved(@"Z:\작업물\",unc+@"\작업")!=null ||
                saved(@"C:\Downloads\",unc)!=null || saved(@"Z:\작업\..\작업\",unc)!=null ||
                saved(@"Z:\작업/../작업\",unc)!=null || saved(@"\\?\Z:\작업\",unc)!=null ||
                DocumentWindowBinding.SharedPath("빈 문서 1 - 한글",unc,drive)!=null)
                throw new Exception("Saved HWP shared path did not require an exact mapped drive or WebDAV root.");
            var parent=Window("Parent.hwpx",IntPtr.Zero,false);
            var existing=Window("빈 문서 2 - 한글",IntPtr.Zero,false);
            var before=Native.Visible();
            var child=Window("빈 문서 3 - 한글",IntPtr.Zero,false);
            var dialog=Window("빈 문서 4 - 한글",child,false);
            var otherFile=Window("다른.hwp [C:\\docs\\] - 한글",IntPtr.Zero,false);
            if(!DocumentWindowBinding.Eligible(child,parent,before) || DocumentWindowBinding.Eligible(dialog,parent,before) ||
                DocumentWindowBinding.Eligible(existing,parent,before) || DocumentWindowBinding.Eligible(otherFile,parent,before))
                throw new Exception("New document attribution did not distinguish new frame, dialog and existing windows.");
            var id=Guid.NewGuid().ToString("D");
            var source=Path.GetFileName(parentDir);
            var childDir=Path.Combine(Path.GetDirectoryName(parentDir),id);
            try {
                var pinned=DocumentWindowBinding.Pin(child,id,source,"빈 문서 3");
                pinned.Publish(parentDir); pinned.Publish(parentDir);
                if(!File.Exists(Path.Combine(parentDir,"new-doc-"+id+".json")) ||
                    DocumentWindowBinding.Load(id,Guid.NewGuid().ToString("D"))!=null) throw new Exception("Child publication or parent identity failed.");
                var view=new Session(childDir);
                var flags=BindingFlags.NonPublic|BindingFlags.Instance;
                var find=typeof(Session).GetMethod("FindMain",flags);
                SetWindowText(child,"수정본.hwpx [C:\\docs\\] - 한글");
                if((IntPtr)find.Invoke(view,new object[]{Native.Visible()})!=child ||
                    (string)typeof(Session).GetField("workingName",flags).GetValue(view)!="수정본.hwpx") throw new Exception("First save lost child identity.");
                DestroyWindow(child);
                if((IntPtr)find.Invoke(view,new object[]{Native.Visible()})!=IntPtr.Zero || pinned.IsLive())
                    throw new Exception("Closed Hancom child was rebound.");
            } finally {
                File.Delete(DocumentWindowBinding.Record(id));
                File.Delete(Path.Combine(parentDir,"new-doc-"+id+".json"));
                if(Directory.Exists(childDir)) Directory.Delete(childDir,true);
            }
        }

        static void CloseChecks(string directory) {
            var session=new Session(directory);
            var main=Window("Document A.hwpx",IntPtr.Zero,false);
            var other=Window("Document B.hwpx",IntPtr.Zero,false);
            var flags=BindingFlags.Instance|BindingFlags.NonPublic;
            var type=typeof(Session);
            var state=type.GetField("closeState",flags);
            var observe=type.GetMethod("ObserveClose",flags);
            type.GetField("boundWindow",flags).SetValue(session,main);
            type.GetField("boundPid",flags).SetValue(session,Native.Pid(main));
            type.GetField("main",flags).SetValue(session,main);
            var request=(ViewRequest)type.GetField("req",flags).GetValue(session);
            request.editSession=Guid.NewGuid().ToString();
            var directoryInfo=Directory.CreateDirectory(Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.LocalApplicationData),
                "Parallex","Edits",request.editSession));
            try {
                File.WriteAllText(Path.Combine(directoryInfo.FullName,"Renamed.hwpx"),"test");
                SetWindowText(main,"Renamed.hwpx - 한글");
                var find=type.GetMethod("FindMain",flags);
                var both=new object[]{new List<IntPtr>{main,other}};
                if((IntPtr)find.Invoke(session,both)!=main) throw new Exception("Save As lost the original document HWND");
                SetWindowText(main,@"Renamed.hwpx [C:\Other\] - 한글");
                if((IntPtr)find.Invoke(session,both)!=IntPtr.Zero) throw new Exception("Accepted another folder's namesake");
                SetWindowText(main,"Unrelated.hwpx - 한글");
                SetWindowText(other,"Renamed.hwpx - 한글");
                if((IntPtr)find.Invoke(session,both)!=IntPtr.Zero) throw new Exception("Save As attached a different document");
                SetWindowText(main,"Renamed.hwpx - 한글");
            } finally { directoryInfo.Delete(true); }
            state.SetValue(session,"sent");
            type.GetField("sawCloseDialog",flags).SetValue(session,true);
            EnableWindow(main,false);
            observe.Invoke(session,null);
            if((string)state.GetValue(session)!="sent") throw new Exception("Showing a save prompt closed the viewer");
            EnableWindow(main,true);
            type.GetField("closeTransition",flags).SetValue(session,DateTime.UtcNow.AddSeconds(-2));
            observe.Invoke(session,null);
            if((string)state.GetValue(session)!="returned") throw new Exception("Cancel did not restore editing");
            type.GetField("main",flags).SetValue(session,IntPtr.Zero);
            SetWindowText(main,"Document C.hwpx");
            observe.Invoke(session,null);
            if((string)state.GetValue(session)!="returned") throw new Exception("A different visible document was treated as closed");
            SetWindowText(main,"빈 문서 1 - 한글");
            type.GetField("closeTransition",flags).SetValue(session,DateTime.UtcNow.AddSeconds(-2));
            observe.Invoke(session,null);
            if((string)state.GetValue(session)!="closed") throw new Exception("Last-document blank window was not recognized");
            state.SetValue(session,"sent");
            ShowWindow(main,0);
            observe.Invoke(session,null);
            if((string)state.GetValue(session)!="sent") throw new Exception("Temporary disappearance closed the viewer");
            DestroyWindow(main);
            observe.Invoke(session,null);
            if((string)state.GetValue(session)!="closed" || !Native.IsWindow(other))
                throw new Exception("Destroyed document was not independently confirmed");

            foreach(var family in new[]{"word","excel","powerpoint"}) {
                var original=new Session(directory);
                ((ViewRequest)type.GetField("req",flags).GetValue(original)).family=family;
                var w=Window("Saved Office document",IntPtr.Zero,false);
                type.GetField("boundWindow",flags).SetValue(original,w);
                type.GetField("boundPid",flags).SetValue(original,Native.Pid(w));
                var ended=type.GetField("documentEnded",flags);
                var since=type.GetField("emptyOfficeSince",flags);
                try {
                    ShowWindow(w,0);
                    observe.Invoke(original,null);
                    if((bool)ended.GetValue(original)) throw new Exception("A hidden "+family+" window signalled a close");
                    ShowWindow(w,4);
                    SetWindowText(w,"Unrelated document");
                    observe.Invoke(original,null);
                    if((bool)ended.GetValue(original)) throw new Exception("A transient title closed "+family);
                    SetWindowText(w,family);
                    observe.Invoke(original,null);
                    if((bool)ended.GetValue(original)) throw new Exception("An unstable application caption closed "+family);
                    since.SetValue(original,DateTime.UtcNow.AddSeconds(-2));
                    observe.Invoke(original,null);
                    if(!(bool)ended.GetValue(original)) throw new Exception("A confirmed empty "+family+" shell was left open");
                    SetWindowText(w,request.title+" - "+family);
                    if((IntPtr)type.GetMethod("FindMain",flags).Invoke(original,new object[]{Native.Visible()})!=IntPtr.Zero)
                        throw new Exception("A closed session reattached to "+family);
                    ended.SetValue(original,false);
                    SetWindowText(other,"Other document - "+family);
                    state.SetValue(original,"sent");
                    ShowWindow(w,0);
                    type.GetField("closeTransition",flags).SetValue(original,DateTime.UtcNow.AddSeconds(-2));
                    observe.Invoke(original,null);
                    if((string)state.GetValue(original)!="sent")
                        throw new Exception("A background "+family+" document was closed by mistake");
                    SetWindowText(w,family);
                    observe.Invoke(original,null);
                    if((string)state.GetValue(original)!="sent")
                        throw new Exception("An unstable hidden "+family+" shell was acknowledged");
                    type.GetField("closeTransition",flags).SetValue(original,DateTime.UtcNow.AddSeconds(-2));
                    observe.Invoke(original,null);
                    if((string)state.GetValue(original)!="closed" || !Native.IsWindowVisible(other))
                        throw new Exception("Closing the background "+family+" window was not independently acknowledged");
                    state.SetValue(original,null);
                } finally { DestroyWindow(w); }
                observe.Invoke(original,null);
                if(!(bool)ended.GetValue(original)) throw new Exception("Guest File > Close was missed for "+family);
            }
        }

        static FrameLayout Layout(IntPtr parent, Rectangle parentRect, IntPtr popup, Rectangle popupRect) {
            var layers=new List<IntPtr> { parent };
            var rects=new Dictionary<IntPtr,Rectangle> { {parent,parentRect} };
            var region=parentRect;
            if(popup!=IntPtr.Zero) {
                layers.Add(popup);
                rects.Add(popup,popupRect);
                region=Rectangle.Union(region,popupRect);
            }
            return new FrameLayout("test",layers,rects,region);
        }

        static void PointerChecks() {
            var doc=new IntPtr(1); var tip=new IntPtr(2);
            var rect=new Rectangle(100,100,400,300);
            var body=Layout(doc,rect,IntPtr.Zero,Rectangle.Empty);
            var withTip=Layout(doc,rect,tip,new Rectangle(200,150,80,30));
            var leftMenu=Layout(doc,rect,tip,new Rectangle(40,160,60,50));
            Native.Pt screen;
            IntPtr target;
            if(!body.TryPointerTarget(withTip,50,70,out screen,out target) ||
                target!=doc || screen.x!=150 || screen.y!=170)
                throw new Exception("An unrelated tooltip swallowed a document click");
            if(!leftMenu.TryPointerTarget(body,110,70,out screen,out target) ||
                target!=doc || screen.x!=150 || screen.y!=170)
                throw new Exception("The pointer moved when the frame origin changed");
            if(body.TryPointerTarget(withTip,120,60,out screen,out target) ||
                withTip.TryPointerTarget(body,120,60,out screen,out target))
                throw new Exception("A pointer landed on a different surface");
            rect.Offset(5,0);
            if(body.TryPointerTarget(Layout(doc,rect,IntPtr.Zero,Rectangle.Empty),50,70,out screen,out target))
                throw new Exception("A stale pointer was delivered after its target moved");
        }

        public static void Run() {
            PointerChecks();
            ExcelOpenChecks();
            string id=Guid.NewGuid().ToString(), directory=Path.Combine(Path.GetTempPath(),id);
            var desktop=CreateDesktop("Parallex-test-"+id,IntPtr.Zero,IntPtr.Zero,0,0x10000000,IntPtr.Zero);
            if(desktop==IntPtr.Zero) throw new Win32Exception();
            try {
                Directory.CreateDirectory(directory);
                File.WriteAllText(Path.Combine(directory,"request.json"),
                    "{\"session\":\""+id+"\",\"title\":\"Document A.hwpx\",\"family\":\"hwp\"}");
                Exception failure=null;
                // The windows exist exclusively on this test desktop. Never switch the user's desktop.
                var thread=new Thread(delegate() {
                    try {
                        if(!SetThreadDesktop(desktop)) throw new Win32Exception();
                        Exercise(directory);
                    } catch(Exception e) { failure=e; }
                });
                thread.Start();
                thread.Join();
                if(failure!=null) throw new InvalidOperationException("Nested menu test failed",failure);
            } finally {
                CloseDesktop(desktop);
                if(Directory.Exists(directory)) Directory.Delete(directory,true);
            }
        }
        static void ExcelOpenChecks() {
            var check=new ExcelOpenObservation();
            var at=DateTime.UtcNow;
            if(check.Observe(at,at,true,false,false)!=ExcelOpenAction.Wait ||
                check.Observe(at.AddSeconds(13),at,true,false,false)!=ExcelOpenAction.Wait ||
                check.Observe(at.AddSeconds(14),at,false,false,false)!=ExcelOpenAction.Wait ||
                check.Observe(at.AddSeconds(29),at,false,false,false)!=ExcelOpenAction.Wait ||
                check.Observe(at.AddSeconds(31),at,false,false,false)!=ExcelOpenAction.Retry)
                throw new Exception("Workbook retry did not wait for an idle Excel relay to exit.");
            if(check.Observe(at.AddSeconds(31),at,false,true,false)!=ExcelOpenAction.Stop ||
                check.Observe(at.AddSeconds(31),at,false,false,true)!=ExcelOpenAction.Stop ||
                check.Observe(at.AddMinutes(2),at,false,false,false)!=ExcelOpenAction.Stop)
                throw new Exception("Workbook retry ignored a modal, observed document, or expired request.");
        }
    }
}
