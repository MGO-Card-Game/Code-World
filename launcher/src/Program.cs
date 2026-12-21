using System;
using System.Diagnostics;
using System.IO;
using System.Net;
using System.Net.Http;
using System.Reflection;
using System.Threading;
using System.Threading.Tasks;
using System.Windows;

[assembly: AssemblyTitle("骰境登峰 · 测试版启动器")]
[assembly: AssemblyProduct("Dicebound Launcher")]
[assembly: AssemblyVersion("1.0.0.0")]

namespace Dicebound
{
    internal sealed class Program
    {
        readonly byte[] key = Resources.Read("public.bin");
        readonly View view = new View();
        readonly CancellationTokenSource closing = new CancellationTokenSource();
        readonly InstallStore store;
        readonly Release seed;
        Release available;
        RoomHealth room;
        bool busy;

        [STAThread]
        static void Main()
        {
            bool created;
            using (var mutex = new Mutex(true, @"Local\Dicebound.TestLauncher.v1", out created))
            {
                if (!created) { MessageBox.Show("启动器已在运行。", "骰境登峰"); return; }
                try
                {
                    ServicePointManager.SecurityProtocol = SecurityProtocolType.Tls12;
                    var application = new Application();
                    var program = new Program(Path.Combine(Environment.GetFolderPath(
                        Environment.SpecialFolder.LocalApplicationData), "Dicebound", "Test"));
                    application.Run(program.view.Window);
                }
                catch (Exception error)
                {
                    MessageBox.Show(error.GetBaseException().Message, "骰境登峰 · 无法打开启动器");
                }
            }
        }

        internal Program(string root)
        {
            store = new InstallStore(root, key);
            var embedded = Resources.Read(Release.Channel);
            if (embedded != null) seed = Release.Verify(embedded, key);
            view.Notes(Current ?? seed);
            view.Window.Closed += delegate { closing.Cancel(); };
            view.Window.Loaded += delegate { Run(Check); };
            view.Repair.Click += delegate { Run(Repair); };
            view.Primary.Click += delegate { if (Current == null) Run(Check); else Run(Play); };
            view.Rollback.Click += delegate { Run(Rollback); };
            view.Refresh.Click += delegate { Run(Check); };
            view.Update.Click += delegate {
                if (available != null && MessageBox.Show(view.Window, "安装 v" + available.Version +
                    "？若与房间服不匹配，只能游玩本机双人。可用“上一版”恢复。",
                    "更新测试版", MessageBoxButton.OKCancel) == MessageBoxResult.OK) Run(Update);
            };
        }

        Release Current { get { return store.Current == null ? null : store.Current.Info; } }
        string VersionLabel { get { return Current == null ? "尚未安装" : "已安装 v" + Current.Version; } }

        async void Run(Func<Task> action)
        {
            if (busy) return;
            busy = true;
            view.Buttons(true, Current != null, store.Previous != null, false);
            try { await action(); }
            catch (Exception error)
            {
                if (!closing.IsCancellationRequested)
                    view.Status("操作未完成 · " + VersionLabel, Describe(error));
            }
            finally
            {
                busy = false;
                view.Notes(available ?? Current ?? seed);
                view.Room(room, Current);
                view.Rollback.Content = store.Paused ? "恢复新版" : "上一版";
                view.Buttons(false, Current != null, store.Previous != null, available != null);
            }
        }

        static string Describe(Exception error)
        {
            if (error is OperationCanceledException) return "网络超时，请稍后重试";
            if (error is HttpRequestException) return "无法连接 GitHub，请检查网络后重试";
            return error.GetBaseException().Message;
        }

        async Task Probe()
        {
            try { room = await Task.Run(() => RoomHealth.Probe(closing.Token)); }
            catch (Exception) { room = null; }
            view.Room(room, Current);
        }

        async Task Check()
        {
            view.Status("正在检查更新", VersionLabel + "   ·   GitHub 测试频道");
            var health = Probe();
            var online = Github.Check(key, closing.Token);
            available = null;
            string notice = null;
            Release latest = null;
            try { latest = await online; }
            catch (Exception e) { notice = Describe(e); }
            await health;
            closing.Token.ThrowIfCancellationRequested();
            if (Current == null && seed != null && latest != null && latest.Compare(seed) > 0
                && room != null && room.Compatible(seed) && !room.Compatible(latest))
                await Install(seed);
            if (seed != null && (latest == null || seed.Compare(latest) > 0)) latest = seed;
            if (latest != null && (Current == null || latest.Compare(Current) > 0))
            {
                available = latest;
                view.Notes(available);
                if (Current != null && (store.Paused || !InstallStore.CanUpdate(latest, Current, room)))
                {
                    view.Status("发现新版 v" + latest.Version, VersionLabel +
                        (store.Paused ? "   ·   已暂停自动更新" : "   ·   等待房间服匹配，可手动更新"));
                    return;
                }
                await Update();
                return;
            }
            if (Current == null)
            {
                view.Status("尚未安装游戏", notice ?? "未找到可安装版本");
                return;
            }
            if (!await Task.Run(() => store.Current.Intact()))
            {
                view.Status("本地文件损坏", VersionLabel + "   ·   请点击修复游戏");
                return;
            }
            if (store.Paused) notice = "已暂停自动更新";
            view.Status("游戏已就绪", VersionLabel + "   ·   " + (notice ?? "当前已是最新版本"));
        }

        async Task Update()
        {
            var target = available;
            bool fallback = false;
            try { await Install(target); }
            catch (Exception)
            {
                if (Current != null || seed == null || target.Same(seed) || closing.IsCancellationRequested) throw;
                fallback = true;
            }
            if (fallback)
            {
                await Install(seed);
                view.Status("已安装内置版本", "新版下载失败，可稍后重试");
                return;
            }
            available = null;
            view.Status("游戏已就绪", VersionLabel + (target.Same(seed) ? "   ·   来自内置游戏包" : "   ·   更新完成"));
        }

        async Task Install(Release target)
        {
            bool local = target.Same(seed);
            IFeed feed = local ? (IFeed)new Bundled() : new Github(target.Version);
            string label = (local ? "正在安装" : "正在下载") + " v" + target.Version;
            view.Status(label, "准备文件…", 0);
            var throttle = Stopwatch.StartNew();
            await Task.Run(() => store.Install(target, feed, (stage, bytes, total) => {
                if (throttle.ElapsedMilliseconds < 80 && bytes != total) return;
                throttle.Restart();
                double ratio = total == 0 ? 1 : (double)bytes / total;
                string detail = string.Format("{0}    {1:F1} / {2:F1} MB     {3:P0}", stage, bytes / 1e6, total / 1e6, ratio);
                view.Window.Dispatcher.InvokeAsync(() => view.Status(label, detail, ratio));
            }, closing.Token));
        }

        async Task Repair()
        {
            view.Status("正在校验本地文件", VersionLabel);
            if (await Task.Run(() => store.Current.Intact()))
            {
                view.Status("文件完整", VersionLabel + "   ·   无需重新下载");
                return;
            }
            await Install(Current);
            view.Status("修复完成", VersionLabel);
        }

        async Task Rollback()
        {
            view.Status("正在切换版本", "检查上一版游戏文件…");
            await Task.Run(() => store.Rollback());
            available = null;
            view.Status("已切换版本", VersionLabel +
                (store.Paused ? "   ·   已暂停自动更新" : "   ·   已恢复自动更新"));
        }

        async Task Play()
        {
            view.Status("正在启动游戏", VersionLabel);
            using (var game = await Task.Run(() => store.Current.Start()))
            {
                if (game == null || await Task.Run(() => game.WaitForExit(1800)) && game.ExitCode != 0)
                    throw new IOException("启动失败，请修复游戏或切换至上一版");
            }
            view.Window.Close();
        }
    }
}
