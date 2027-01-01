using System;
using System.Threading;
using System.Windows.Forms;
using Windows.Foundation;
using Windows.Services.Store;

namespace Twinphone
{
    internal static class StoreUpdate
    {
        public static void Check(Form form)
        {
            if (!Program.Packaged) return;
            Thread t = new Thread(delegate()
            {
                try
                {
                    Thread.Sleep(1500);
                    StoreContext ctx = StoreContext.GetDefault();
                    var op = ctx.GetAppAndOptionalStorePackageUpdatesAsync();
                    DateTime end = DateTime.Now.AddSeconds(60);
                    while (op.Status == AsyncStatus.Started && DateTime.Now < end) Thread.Sleep(200);
                    if (op.Status != AsyncStatus.Completed) { Log.Info("Store update check: " + op.Status); return; }
                    int count = op.GetResults().Count;
                    Log.Info("Store updates: " + count);
                    if (count == 0 || form.IsDisposed) return;
                    form.BeginInvoke((Action)delegate { Offer(form); });
                }
                catch (Exception e) { Log.Info("Store update check: " + e.Message); }
            });
            t.IsBackground = true;
            t.Start();
        }

        private static void Offer(Form form)
        {
            using (Form f = Dialogs.Build(form, L.T("updateTitle"), L.T("updateText"), L.T("updateNow"), L.T("later"), false))
                if (f.ShowDialog(form) == DialogResult.OK) Program.OpenPath("ms-windows-store://pdp/?PFN=" + Program.PackageFamily);
        }
    }
}
