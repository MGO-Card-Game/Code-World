using System;
using System.Collections.Generic;
using System.Diagnostics;
using System.IO;
using System.Linq;
using System.Net;
using System.Net.Http;
using System.Security.Cryptography;
using System.Text;
using System.Threading;
using System.Threading.Tasks;
using System.Web.Script.Serialization;
using System.Windows;
using System.Windows.Media;
using System.Windows.Media.Imaging;

namespace Dicebound
{
    internal sealed class Tests
    {
        static readonly CancellationToken None = CancellationToken.None;
        static readonly Action<string, long, long> Ignore = delegate {};
        static readonly JavaScriptSerializer Json = new JavaScriptSerializer();

        static void Assert(bool condition, string test)
        {
            if (!condition) throw new Exception("FAIL " + test);
            Console.WriteLine("PASS " + test);
        }

        sealed class PackOnly : IFeed
        {
            public byte[] Data;
            public int Requests;
            public async Task Copy(string name, Stream output, long limit, Action<long> progress, CancellationToken token)
            {
                if (name != Release.Pack) throw new Exception("Unexpected engine download");
                Requests++;
                using (var input = new MemoryStream(Data))
                    await Transfer.Copy(input, output, limit, progress, token);
            }
        }

        sealed class FakeGithub : HttpMessageHandler
        {
            public Release Next;
            public byte[] Pack;
            public bool RejectRedirect;
            protected override Task<HttpResponseMessage> SendAsync(HttpRequestMessage request, CancellationToken token)
            {
                string url = request.RequestUri.AbsoluteUri;
                const string root = "https://github.com/MGO-Card-Game/Code-World/releases/download/dicebound-test";
                var response = new HttpResponseMessage(HttpStatusCode.OK);
                if (url == root + "/channel.json")
                    response.Content = new ByteArrayContent(Next.Envelope);
                else if (url == root + "-v" + Next.Version + "/Dicebound.pck")
                {
                    response.StatusCode = HttpStatusCode.Found;
                    response.Headers.Location = new Uri(RejectRedirect ?
                        "https://githubusercontent.com.example.org/file" : "https://release-assets.githubusercontent.com/file");
                }
                else if (url == "https://release-assets.githubusercontent.com/file")
                    response.Content = new ByteArrayContent(Pack);
                else throw new Exception("Unexpected download " + url);
                return Task.FromResult(response);
            }
        }

        static Release SignTestVersion(Release original, RSACryptoServiceProvider signer, byte[] pack)
        {
            var payload = Convert.FromBase64String(Json.Deserialize<Dictionary<string, string>>(
                Encoding.UTF8.GetString(original.Envelope))["payload"]);
            var copy = Json.Deserialize<Release>(Encoding.UTF8.GetString(payload));
            copy.Version = pack == null ? "0.1.0" : "0.1.1";
            if (pack != null)
            {
                copy.Content = new string('a', 64);
                copy.Files[Release.Pack] = new Asset { Size = pack.Length, Sha256 = Asset.Hash(new MemoryStream(pack)) };
            }
            payload = Encoding.UTF8.GetBytes(Json.Serialize(copy));
            var envelope = new { payload = Convert.ToBase64String(payload),
                signature = Convert.ToBase64String(signer.SignData(payload, "SHA256")) };
            return Release.Verify(Encoding.UTF8.GetBytes(Json.Serialize(envelope)), signer.ExportCspBlob(false));
        }

        static void Smoke(string folder, string work)
        {
            var log = Path.Combine(work, "smoke.log");
            using (var process = Process.Start(new ProcessStartInfo(Path.Combine(folder, Release.Engine),
                "--headless --quit-after 30 --log-file \"" + log + "\" -- --profile=launcher-smoke") {
                WorkingDirectory = folder, UseShellExecute = false, CreateNoWindow = true, WindowStyle = ProcessWindowStyle.Hidden }))
            {
                if (!process.WaitForExit(30000)) { process.Kill(); throw new TimeoutException(); }
                string text = File.ReadAllText(log);
                Assert(process.ExitCode == 0 && !text.Contains("ERROR:") && text.Contains("Godot Engine"), "real client boot");
            }
        }

        static void InstallTests(string work, Release source)
        {
            using (var signer = new RSACryptoServiceProvider(2048, new CspParameters(24)))
            {
                signer.PersistKeyInCsp = false;
                byte[] key = signer.ExportCspBlob(false);
                bool rejected = false;
                try { Release.Verify(source.Envelope, key); } catch (InvalidDataException) { rejected = true; }
                Assert(rejected, "wrong signing key rejected");
                var initial = SignTestVersion(source, signer, null);
                var pack = Encoding.UTF8.GetBytes("content update only");
                var next = SignTestVersion(source, signer, pack);
                var root = Path.Combine(work, "install");
                var store = new InstallStore(root, key);
                store.Install(initial, new Bundled(), Ignore, None).GetAwaiter().GetResult();
                Assert(store.Current.Intact() && store.Previous == null, "bundled installation");
                string first = store.Current.Folder;
                Smoke(first, work);
                store = new InstallStore(root, key);
                Assert(store.Current.Folder == first, "offline restart");
                var health = new RoomHealth { versions = new RoomHealth.Versions {
                    protocol = initial.Protocol, content = initial.Content } };
                Assert(!InstallStore.CanUpdate(next, initial, health) && !InstallStore.CanUpdate(next, initial, null),
                    "unknown or incompatible room version defers update");
                health.versions.content = next.Content;
                Assert(InstallStore.CanUpdate(next, initial, health), "compatible room update");
                var bad = new PackOnly { Data = new byte[pack.Length] };
                rejected = false;
                try { store.Install(next, bad, Ignore, None).GetAwaiter().GetResult(); }
                catch (InvalidDataException) { rejected = true; }
                Assert(rejected && store.Current.Folder == first && Directory.GetDirectories(root).Length == 1,
                    "corrupt download leaves current untouched");
                var good = new PackOnly { Data = pack };
                var cancel = new CancellationTokenSource();
                rejected = false;
                try { store.Install(next, good, delegate { cancel.Cancel(); }, cancel.Token).GetAwaiter().GetResult(); }
                catch (OperationCanceledException) { rejected = true; }
                Assert(rejected && store.Current.Folder == first, "interrupted update");
                var mock = new FakeGithub { Next = next, Pack = pack, RejectRedirect = true };
                using (var http = new HttpClient(mock))
                {
                    var latest = Github.Check(key, None, http).GetAwaiter().GetResult();
                    var feed = new Github(latest.Version, http);
                    rejected = false;
                    try { store.Install(latest, feed, Ignore, None).GetAwaiter().GetResult(); }
                    catch (InvalidDataException) { rejected = true; }
                    Assert(rejected && store.Current.Folder == first, "untrusted redirect rejected");
                    mock.RejectRedirect = false;
                    store.Install(latest, feed, Ignore, None).GetAwaiter().GetResult();
                    Assert(store.Current.Intact() && store.Previous.Folder == first, "PCK-only update via simulated Releases");
                }
                File.WriteAllText(Path.Combine(store.Current.Folder, Release.Pack), "broken");
                Assert(!store.Current.Intact(), "damaged game detected");
                store.Install(next, good, Ignore, None).GetAwaiter().GetResult();
                Assert(store.Current.Intact() && store.Previous.Folder == first && good.Requests == 2, "repair keeps rollback");
                rejected = false;
                try { store.Install(initial, new Bundled(), Ignore, None).GetAwaiter().GetResult(); }
                catch (InvalidDataException) { rejected = true; }
                Assert(rejected && store.Current.Info.Same(next), "silent downgrade rejected");
                store.Rollback();
                store = new InstallStore(root, key);
                Assert(store.Current.Folder == first && store.Paused && store.Previous.Info.Same(next), "persistent rollback");
                store.Rollback();
                Assert(!store.Paused && store.Current.Info.Same(next), "restore newer version resumes automatic updates");
                store.Rollback();
                File.WriteAllText(Path.Combine(first, Release.Channel), "broken");
                store = new InstallStore(root, key);
                Assert(store.Current.Info.Same(next) && store.Previous == null, "corrupt pointer target recovery");
            }
        }

        static void Preview(string work, Release release, RoomHealth health)
        {
            var app = new Application();
            var view = new View();
            view.Notes(release);
            view.Room(health, release);
            view.Status("游戏已就绪", "已安装 v" + release.Version + "   ·   来自内置游戏包");
            view.Buttons(false, true, false, false);
            var panel = (FrameworkElement)view.Window.Content;
            var size = new Size(960, 642);
            panel.Measure(size);
            panel.Arrange(new Rect(size));
            panel.UpdateLayout();
            var bitmap = new RenderTargetBitmap(960, 642, 96, 96, PixelFormats.Pbgra32);
            bitmap.Render(panel);
            var png = new PngBitmapEncoder();
            png.Frames.Add(BitmapFrame.Create(bitmap));
            using (var file = File.Create(Path.Combine(work, "preview.png"))) png.Save(file);
            view.Window.Close();
            app.Shutdown();
        }

        [STAThread]
        public static int Main(string[] args)
        {
            try
            {
                var release = Release.Verify(Resources.Read(Release.Channel), Resources.Read("public.bin"));
                Assert(release.Files.Count > 3, "signed release manifest");
                RoomHealth room = null;
                if (Environment.GetEnvironmentVariable("DICEBOUND_PROBE_ROOM") == "1")
                {
                    room = RoomHealth.Probe(None).GetAwaiter().GetResult();
                    Console.WriteLine("Room response: " + Json.Serialize(room) + " compatible=" + room.Compatible(release));
                }
                Preview(args[0], release, room);
                InstallTests(args[0], release);
                return 0;
            }
            catch (Exception ex) { Console.Error.WriteLine(ex); return 1; }
        }
    }
}
