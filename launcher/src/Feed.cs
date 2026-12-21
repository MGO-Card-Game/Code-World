using System;
using System.IO;
using System.Net;
using System.Net.Http;
using System.Threading;
using System.Threading.Tasks;

namespace Dicebound
{
    // An install always consumes one signed manifest and exactly the payloads it names.
    internal interface IFeed
    {
        Task Copy(string name, Stream output, long limit, Action<long> progress, CancellationToken token);
    }

    internal static class Transfer
    {
        public static async Task Copy(Stream source, Stream target, long limit, Action<long> progress, CancellationToken token)
        {
            byte[] block = new byte[81920];
            long bytes = 0;
            int count;
            while ((count = await source.ReadAsync(block, 0, block.Length, token).ConfigureAwait(false)) != 0)
            {
                bytes += count;
                if (bytes > limit) throw new InvalidDataException("下载文件超出清单大小");
                await target.WriteAsync(block, 0, count, token).ConfigureAwait(false);
                progress(bytes);
            }
        }
    }

    internal sealed class Bundled : IFeed
    {
        public async Task Copy(string name, Stream output, long limit, Action<long> progress, CancellationToken token)
        {
            using (var source = Resources.Open(name))
            {
                if (source == null) throw new InvalidDataException("内置安装文件不完整");
                await Transfer.Copy(source, output, limit, progress, token).ConfigureAwait(false);
            }
        }
    }

    internal sealed class Github : IFeed
    {
        const string Base = "https://github.com/MGO-Card-Game/Code-World/releases/download/dicebound-test";
        static readonly HttpClient DefaultClient = new HttpClient(new HttpClientHandler { AllowAutoRedirect = false });
        readonly HttpClient client;
        readonly string version;

        public Github(string version, HttpClient client = null)
        {
            this.version = version;
            this.client = client ?? DefaultClient;
        }

        public static async Task<Release> Check(byte[] key, CancellationToken token, HttpClient client = null)
        {
            using (var buffer = new MemoryStream())
            {
                await new Github(null, client).Copy(Release.Channel, buffer, Release.Limit, delegate {}, token);
                return Release.Verify(buffer.ToArray(), key);
            }
        }

        public async Task Copy(string name, Stream output, long limit, Action<long> progress, CancellationToken token)
        {
            var uri = new Uri(Base + (version == null ? "" : "-v" + version) + "/" + name);
            using (var timeout = CancellationTokenSource.CreateLinkedTokenSource(token))
            {
                timeout.CancelAfter(TimeSpan.FromSeconds(version == null ? 8 : 90));
                for (int i = 0; i < 5; i++)
                {
                    using (var request = new HttpRequestMessage(HttpMethod.Get, uri))
                    {
                        request.Headers.UserAgent.ParseAdd("DiceboundLauncher/1.0");
                        using (var response = await client.SendAsync(request, HttpCompletionOption.ResponseHeadersRead,
                            timeout.Token).ConfigureAwait(false))
                        {
                            int code = (int)response.StatusCode;
                            if (code >= 300 && code < 400 && response.Headers.Location != null)
                            {
                                uri = new Uri(uri, response.Headers.Location);
                                if (uri.Scheme != "https" || !(uri.Host == "github.com" ||
                                    uri.Host.EndsWith(".githubusercontent.com", StringComparison.OrdinalIgnoreCase)))
                                    throw new InvalidDataException("无法验证下载地址");
                                continue;
                            }
                            if (response.StatusCode == HttpStatusCode.NotFound && version == null)
                                throw new FileNotFoundException("测试频道尚未发布");
                            response.EnsureSuccessStatusCode();
                            using (var source = await response.Content.ReadAsStreamAsync().ConfigureAwait(false))
                            using (timeout.Token.Register(source.Dispose))
                            {
                                await Transfer.Copy(source, output, limit, n => {
                                    timeout.CancelAfter(TimeSpan.FromSeconds(45));
                                    progress(n);
                                }, timeout.Token).ConfigureAwait(false);
                            }
                            return;
                        }
                    }
                }
                throw new IOException("下载重定向次数过多");
            }
        }
    }
}
