using System;
using System.IO;
using System.Linq;
using System.Net.Security;
using System.Net.Sockets;
using System.Net.WebSockets;
using System.Security.Cryptography;
using System.Security.Cryptography.X509Certificates;
using System.Text;
using System.Threading;
using System.Threading.Tasks;
using System.Web.Script.Serialization;

namespace Dicebound
{
    internal sealed class RoomHealth
    {
        public sealed class Versions
        {
            public int protocol { get; set; }
            public string content { get; set; }
        }

        public string type { get; set; }
        public bool ok { get; set; }
        public int players { get; set; }
        public int rooms { get; set; }
        public Versions versions { get; set; }

        public bool Compatible(Release release)
        {
            return versions.protocol == release.Protocol && versions.content == release.Content;
        }

        // Scope the game's bundled TLS certificate to this listener only, never GitHub.
        static bool Pinned(object sender, X509Certificate cert, X509Chain chain, SslPolicyErrors errors)
        {
            if (cert == null || (errors & SslPolicyErrors.RemoteCertificateNameMismatch) != 0) return false;
            using (var pin = new X509Certificate2(Resources.Read("room.pem")))
                return pin.RawData.SequenceEqual(cert.GetRawCertData()) &&
                    pin.NotBefore <= DateTime.Now && DateTime.Now < pin.NotAfter;
        }

        public static async Task<RoomHealth> Probe(CancellationToken token)
        {
            var uri = new Uri(Encoding.UTF8.GetString(Resources.Read("endpoint")));
            using (var timeout = CancellationTokenSource.CreateLinkedTokenSource(token))
            using (var tcp = new TcpClient())
            using (timeout.Token.Register(tcp.Close))
            {
                timeout.CancelAfter(5000);
                await tcp.ConnectAsync(uri.Host, uri.Port).ConfigureAwait(false);
                using (var tls = new SslStream(tcp.GetStream(), false, Pinned))
                {
                    await tls.AuthenticateAsClientAsync("dicebound-room.invalid", null,
                        System.Security.Authentication.SslProtocols.Tls12, false).ConfigureAwait(false);
                    // Framework ClientWebSocket does not expose per-socket certificate validation.
                    // Upgrade the pinned stream, then use the framework for all WS framing.
                    Upgrade(tls, uri);
                    using (var ws = WebSocket.CreateClientWebSocket(tls, null, 4096, 4096,
                        TimeSpan.Zero, false, WebSocket.CreateClientBuffer(4096, 4096)))
                    {
                        var request = Encoding.UTF8.GetBytes("{\"type\":\"health\"}");
                        await ws.SendAsync(new ArraySegment<byte>(request), WebSocketMessageType.Text, true, timeout.Token)
                            .ConfigureAwait(false);
                        byte[] buffer = new byte[4096];
                        int count = 0;
                        WebSocketReceiveResult frame;
                        do
                        {
                            frame = await ws.ReceiveAsync(new ArraySegment<byte>(buffer, count, buffer.Length - count),
                                timeout.Token).ConfigureAwait(false);
                            count += frame.Count;
                            if (count >= buffer.Length || frame.MessageType != WebSocketMessageType.Text)
                                throw new InvalidDataException();
                        } while (!frame.EndOfMessage);
                        var result = new JavaScriptSerializer().Deserialize<RoomHealth>(Encoding.UTF8.GetString(buffer, 0, count));
                        if (result.type != "health" || !result.ok || result.versions == null)
                            throw new InvalidDataException();
                        return result;
                    }
                }
            }
        }

        static void Upgrade(Stream stream, Uri uri)
        {
            byte[] bytes = new byte[16];
            using (var rng = RandomNumberGenerator.Create()) rng.GetBytes(bytes);
            string nonce = Convert.ToBase64String(bytes);
            var request = Encoding.ASCII.GetBytes("GET " + uri.PathAndQuery + " HTTP/1.1\r\nHost: " + uri.Authority +
                "\r\nUpgrade: websocket\r\nConnection: Upgrade\r\nSec-WebSocket-Version: 13\r\nSec-WebSocket-Key: " +
                nonce + "\r\n\r\n");
            stream.Write(request, 0, request.Length);
            using (var sha = SHA1.Create())
            {
                string expected = Convert.ToBase64String(sha.ComputeHash(Encoding.ASCII.GetBytes(
                    nonce + "258EAFA5-E914-47DA-95CA-C5AB0DC85B11")));
                var header = new StringBuilder();
                while (header.Length < 8192)
                {
                    int c = stream.ReadByte();
                    if (c < 0) break;
                    header.Append((char)c);
                    if (c != 10 || !header.ToString().EndsWith("\r\n\r\n", StringComparison.Ordinal)) continue;
                    var lines = header.ToString().Split('\n');
                    if (lines[0].StartsWith("HTTP/1.1 101 ", StringComparison.Ordinal) &&
                        lines.Any(l => l.StartsWith("Sec-WebSocket-Accept:", StringComparison.OrdinalIgnoreCase)
                            && l.Substring(l.IndexOf(':') + 1).Trim() == expected)) return;
                    break;
                }
            }
            throw new InvalidDataException("房间服握手失败");
        }
    }
}
