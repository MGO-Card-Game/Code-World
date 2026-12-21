using System;
using System.Collections.Generic;
using System.IO;
using System.Linq;
using System.Reflection;
using System.Security.Cryptography;
using System.Text;
using System.Text.RegularExpressions;
using System.Web.Script.Serialization;

namespace Dicebound
{
    internal static class Resources
    {
        public static Stream Open(string name)
        {
            return Assembly.GetExecutingAssembly().GetManifestResourceStream(name);
        }

        public static byte[] Read(string name)
        {
            using (var stream = Open(name))
            using (var output = new MemoryStream())
            {
                if (stream == null) return null;
                stream.CopyTo(output);
                return output.ToArray();
            }
        }
    }

    internal sealed class Asset
    {
        public long Size { get; set; }
        public string Sha256 { get; set; }

        public static string Hash(Stream stream)
        {
            using (var sha = SHA256.Create())
                return BitConverter.ToString(sha.ComputeHash(stream)).Replace("-", "").ToLowerInvariant();
        }

        public bool Matches(string path)
        {
            if (!File.Exists(path)) return false;
            using (var stream = File.OpenRead(path))
                return stream.Length == Size && Hash(stream) == Sha256;
        }

        public void Validate()
        {
            if (Size < 1 || Size > 1024L * 1024 * 1024 ||
                !Regex.IsMatch(Sha256 ?? "", @"\A[a-f0-9]{64}\z"))
                throw new InvalidDataException("文件校验信息无效");
        }
    }

    internal sealed class Release
    {
        public const string Engine = "Dicebound.exe";
        public const string Pack = "Dicebound.pck";
        public const string RuntimeName = "runtime.zip";
        public const string Channel = "channel.json";
        public const int Limit = 65536;
        public string Product { get; set; }
        public string Version { get; set; }
        public string Commit { get; set; }
        public string Notes { get; set; }
        public int Protocol { get; set; }
        public string Content { get; set; }
        public Asset Runtime { get; set; }
        public Dictionary<string, Asset> Files { get; set; }
        public byte[] Envelope { get; private set; }

        public int Compare(Release other)
        {
            return new Version(Version).CompareTo(new Version(other.Version));
        }

        public bool Same(Release other)
        {
            return other != null && Envelope.SequenceEqual(other.Envelope);
        }

        public static Release Verify(byte[] bytes, byte[] key)
        {
            if (bytes == null || bytes.Length > Limit) throw new InvalidDataException("版本清单过大或缺失");
            var json = new JavaScriptSerializer { MaxJsonLength = Limit, RecursionLimit = 8 };
            var envelope = json.Deserialize<Dictionary<string, string>>(Encoding.UTF8.GetString(bytes));
            var data = Convert.FromBase64String(envelope["payload"]);
            var signature = Convert.FromBase64String(envelope["signature"]);
            using (var rsa = new RSACryptoServiceProvider(new CspParameters(24)))
            {
                rsa.PersistKeyInCsp = false;
                rsa.ImportCspBlob(key);
                if (!rsa.PublicOnly || rsa.KeySize < 2048 || !rsa.VerifyData(data, "SHA256", signature))
                    throw new InvalidDataException("更新签名无效，已拒绝安装");
            }

            var release = json.Deserialize<Release>(Encoding.UTF8.GetString(data));
            if (release.Product != "dicebound-test-win64-v1" ||
                !Regex.IsMatch(release.Version ?? "", @"\A(0|[1-9]\d{0,4})(\.(0|[1-9]\d{0,4})){2}\z") ||
                !Regex.IsMatch(release.Commit ?? "", @"\A[a-f0-9]{7,40}\z") ||
                !Regex.IsMatch(release.Content ?? "", @"\A[a-f0-9]{64}\z") ||
                release.Protocol < 1 || release.Notes == null || release.Notes.Length > 2000 ||
                release.Files.Count > 64 || !release.Files.ContainsKey(Engine) || !release.Files.ContainsKey(Pack))
                throw new InvalidDataException("不支持的测试版本");
            release.Runtime.Validate();
            var seen = new HashSet<string>(StringComparer.OrdinalIgnoreCase);
            foreach (var entry in release.Files)
            {
                string name = entry.Key;
                if (!seen.Add(name) || (name != Engine && name != Pack &&
                    !Regex.IsMatch(name, @"\A(?:Godot-(LICENSE|COPYRIGHT)\.txt|OFL\.txt|LICENSES/[a-zA-Z0-9_-]+/(OFL|LICENSE)\.txt)\z")))
                    throw new InvalidDataException("版本包含未许可的文件");
                entry.Value.Validate();
            }
            release.Envelope = bytes;
            return release;
        }
    }
}
