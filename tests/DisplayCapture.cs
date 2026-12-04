// Compile together with windows/WindowView.cs and run [Parallex.DisplayCapture]::Run().
using System;
using System.Drawing;
using System.Drawing.Imaging;
using System.IO;
using System.Reflection;
using System.Runtime.Serialization;

namespace Parallex {
    public static class DisplayCapture {
        public static void Run() {
            // Exercise the frame comparison without a live desktop or user input.
            var session=(Session)FormatterServices.GetUninitializedObject(typeof(Session));
            var compare=typeof(Session).GetMethod("SamePixels",BindingFlags.NonPublic|BindingFlags.Instance);
            using(var image=new Bitmap(319,181,PixelFormat.Format24bppRgb)) {
                using(var g=Graphics.FromImage(image)) {
                    g.Clear(Color.White);
                    g.DrawLine(Pens.Black,1,1,260,139);
                    g.DrawString("한글 012345",SystemFonts.DefaultFont,Brushes.Black,4,17);
                }
                Func<bool,bool> same=reuse=>(bool)compare.Invoke(session,new object[]{image,reuse});
                if(same(false) || !same(true)) throw new Exception("Initial and unchanged frames were not distinguished.");
                image.SetPixel(158,73,Color.Red);
                if(same(true) || !same(true) || same(false)) throw new Exception("A changed pixel or a forced refresh was lost.");
                using(var stream=new MemoryStream()) {
                    image.Save(stream,ImageFormat.Png); stream.Position=0;
                    using(var decoded=new Bitmap(stream)) {
                        for(int y=0;y<image.Height;y++) for(int x=0;x<image.Width;x++) {
                            if(image.GetPixel(x,y).ToArgb()!=decoded.GetPixel(x,y).ToArgb()) throw new Exception("PNG round trip changed a pixel.");
                        }
                    }
                }
            }
        }
    }
}
