using System;
using System.Threading;
using Windows.ApplicationModel;
using Windows.ApplicationModel.Activation;
using Windows.Foundation;

namespace Twinphone
{
    internal static class Entry
    {
        [STAThread]
        private static int Main(string[] args)
        {
            Program.Ready = StoreUpdate.Check;
            return Program.RunFromExe(typeof(Entry).Assembly.Location, args);
        }
    }

    public static class StoreTask
    {
        private const string Id = "TwinphoneStartup";

        private static T Wait<T>(IAsyncOperation<T> op)
        {
            while (op.Status == AsyncStatus.Started) Thread.Sleep(10);
            if (op.Status != AsyncStatus.Completed) throw op.ErrorCode ?? new InvalidOperationException(op.Status.ToString());
            return op.GetResults();
        }

        public static bool AtStartup()
        {
            try
            {
                IActivatedEventArgs a = AppInstance.GetActivatedEventArgs();
                return a != null && a.Kind == ActivationKind.StartupTask;
            }
            catch { return false; }
        }

        public static bool IsSet()
        {
            StartupTaskState s = Wait(StartupTask.GetAsync(Id)).State;
            return s == StartupTaskState.Enabled || s == StartupTaskState.EnabledByPolicy;
        }

        public static void Set(bool on)
        {
            StartupTask task = Wait(StartupTask.GetAsync(Id));
            if (on)
            {
                StartupTaskState s = Wait(task.RequestEnableAsync());
                Log.Info("Start with Windows: " + s);
            }
            else
            {
                task.Disable();
                Log.Info("Start with Windows off");
            }
        }
    }
}
