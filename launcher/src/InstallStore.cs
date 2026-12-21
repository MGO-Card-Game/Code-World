using System;
using System.Diagnostics;
using System.IO;
using System.IO.Compression;
using System.Linq;
using System.Text.RegularExpressions;
using System.Threading;
using System.Threading.Tasks;

namespace Dicebound
{
    internal sealed class Installation
    {
        public readonly string Folder;
        public readonly Release Info;
        public Installation(string folder, Release release) { Folder = folder; Info = release; }

        public bool Matches(string name, Release release)
        {
            return release.Files[name].Matches(Path.Combine(Folder, name));
        }

        public bool Intact()
        {
            return Info.Files.Keys.All(name => Matches(name, Info));
        }

        public Process Start()
        {
            if (!Intact()) throw new InvalidDataException("游戏文件有损坏，请先修复");
            return Process.Start(new ProcessStartInfo(Path.Combine(Folder, Release.Engine)) {
                WorkingDirectory = Folder, UseShellExecute = false
            });
        }
    }

    internal sealed class InstallStore
    {
        readonly string root;
        readonly string pointer;
        readonly byte[] key;
        public Installation Current { get; private set; }
        public Installation Previous { get; private set; }
        public bool Paused { get; private set; }

        public InstallStore(string root, byte[] key)
        {
            this.root = root;
            this.key = key;
            pointer = Path.Combine(root, "active.txt");
            Directory.CreateDirectory(root);
            Load();
        }

        // The small pointer is the only mutable part of a completed installation.
        // It is replaced on the same volume, after every file is verified.
        void Load()
        {
            if (!File.Exists(pointer)) return;
            var lines = File.ReadAllLines(pointer);
            Current = Read(lines.ElementAtOrDefault(0));
            Previous = Read(lines.ElementAtOrDefault(1));
            Paused = lines.ElementAtOrDefault(2) == "paused";
            if (Current == null && Previous != null)
            {
                Current = Previous;
                Previous = null;
                Paused = true;
            }
        }

        Installation Read(string name)
        {
            if (!Regex.IsMatch(name ?? "", @"\Agame-[a-f0-9]{32}\z")) return null;
            string dir = Path.Combine(root, name);
            try
            {
                if ((File.GetAttributes(dir) & FileAttributes.ReparsePoint) != 0) return null;
                var bytes = File.ReadAllBytes(Path.Combine(dir, Release.Channel));
                return new Installation(dir, Release.Verify(bytes, key));
            }
            catch (Exception) { return null; } // Never run an unsigned local installation.
        }

        void Select(Installation next, Installation previous, bool paused)
        {
            string temp = pointer + ".tmp";
            File.WriteAllLines(temp, new[] { Path.GetFileName(next.Folder),
                previous == null ? "" : Path.GetFileName(previous.Folder), paused ? "paused" : "auto" });
            if (File.Exists(pointer)) File.Replace(temp, pointer, null);
            else File.Move(temp, pointer);
            Current = next;
            Previous = previous;
            Paused = paused;
        }

        public void Rollback()
        {
            if (Previous == null || !Previous.Intact()) throw new InvalidDataException("没有可用的上一版");
            Select(Previous, Current, Previous.Info.Compare(Current.Info) < 0);
        }

        public static bool CanUpdate(Release candidate, Release current, RoomHealth room)
        {
            if (current == null) return true;
            if (candidate.Compare(current) <= 0) return false;
            if (candidate.Content == current.Content && candidate.Protocol == current.Protocol) return true;
            return room != null && room.Compatible(candidate);
        }

        // Only clean our own generated folders. A locked, running version can stay
        // until the next check. Never delete an arbitrary path read from disk.
        public void Clean()
        {
            foreach (string dir in Directory.EnumerateDirectories(root, "game-*"))
            {
                if ((Current != null && Current.Folder == dir) || (Previous != null && Previous.Folder == dir) ||
                    !Regex.IsMatch(Path.GetFileName(dir), @"\Agame-[a-f0-9]{32}\z")) continue;
                try
                {
                    if ((File.GetAttributes(dir) & FileAttributes.ReparsePoint) == 0)
                        Directory.Delete(dir, true);
                }
                catch (IOException) {}
                catch (UnauthorizedAccessException) {}
            }
        }

        static async Task Fetch(IFeed feed, string folder, string name, Asset asset,
            Action<long> progress, CancellationToken token)
        {
            string path = Path.Combine(folder, name);
            using (var file = new FileStream(path, FileMode.CreateNew, FileAccess.Write, FileShare.None))
                await feed.Copy(name, file, asset.Size, progress, token).ConfigureAwait(false);
            if (!asset.Matches(path)) throw new InvalidDataException(name + " 校验失败");
        }

        // Exact allowlist from the signed manifest. ZIP paths never select a destination.
        static void ExtractRuntime(string dir, Release release, string[] names)
        {
            string path = Path.Combine(dir, Release.RuntimeName);
            using (var archive = ZipFile.OpenRead(path))
            {
                if (archive.Entries.Count != names.Length) throw new InvalidDataException("运行包文件数有误");
                foreach (string name in names)
                {
                    var entry = archive.GetEntry(name);
                    if (entry == null || entry.Length != release.Files[name].Size)
                        throw new InvalidDataException("运行包内容不完整");
                    string dest = Path.Combine(dir, name);
                    Directory.CreateDirectory(Path.GetDirectoryName(dest));
                    entry.ExtractToFile(dest);
                }
            }
            File.Delete(path);
        }

        public async Task Install(Release release, IFeed feed, Action<string, long, long> progress, CancellationToken token)
        {
            if (Current != null && release.Compare(Current.Info) < 0)
                throw new InvalidDataException("更新频道版本过旧");
            string dir = Path.Combine(root, "game-" + Guid.NewGuid().ToString("N"));
            Directory.CreateDirectory(dir);
            try
            {
                var next = new Installation(dir, release);
                var names = release.Files.Keys.Where(n => n != Release.Pack).ToArray();
                bool runtime = Current == null || !names.All(n => Current.Matches(n, release));
                bool pack = Current == null || !Current.Matches(Release.Pack, release);
                long total = (runtime ? release.Runtime.Size : 0) + (pack ? release.Files[Release.Pack].Size : 0);
                long done = 0;
                foreach (string name in release.Files.Keys)
                {
                    token.ThrowIfCancellationRequested();
                    if (name == Release.Pack ? pack : runtime) continue;
                    string dest = Path.Combine(dir, name);
                    Directory.CreateDirectory(Path.GetDirectoryName(dest));
                    File.Copy(Path.Combine(Current.Folder, name), dest);
                }
                if (runtime)
                {
                    await Fetch(feed, dir, Release.RuntimeName, release.Runtime,
                        n => progress("游戏引擎", n, total), token).ConfigureAwait(false);
                    done = release.Runtime.Size;
                    ExtractRuntime(dir, release, names);
                }
                if (pack)
                    await Fetch(feed, dir, Release.Pack, release.Files[Release.Pack],
                        n => progress("游戏内容", done + n, total), token).ConfigureAwait(false);

                progress("校验文件", total, total);
                if (!next.Intact()) throw new InvalidDataException("安装文件校验失败");
                File.WriteAllBytes(Path.Combine(dir, Release.Channel), release.Envelope);
                token.ThrowIfCancellationRequested();
                bool keep = Current != null && !release.Same(Current.Info) && Current.Intact();
                Select(next, keep ? Current : Previous, false);
            }
            finally
            {
                Clean();
            }
        }
    }
}
