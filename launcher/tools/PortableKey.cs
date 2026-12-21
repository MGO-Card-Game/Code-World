using System;
using System.Runtime.InteropServices;
using System.Security;
using System.Security.Cryptography;

namespace Dicebound.Tools
{
    // Keep passwords out of PowerShell command lines and immutable managed strings.
    public static class PortableKey
    {
        private static char[] Read(SecureString password)
        {
            var result = new char[password.Length];
            IntPtr buffer = Marshal.SecureStringToGlobalAllocUnicode(password);
            try { Marshal.Copy(buffer, result, 0, result.Length); }
            finally { Marshal.ZeroFreeGlobalAllocUnicode(buffer); }
            return result;
        }

        public static bool Matches(SecureString first, SecureString second)
        {
            char[] a = Read(first);
            char[] b = Read(second);
            try { return CryptographicOperations.FixedTimeEquals(MemoryMarshal.AsBytes(a.AsSpan()), MemoryMarshal.AsBytes(b.AsSpan())); }
            finally { Array.Clear(a, 0, a.Length); Array.Clear(b, 0, b.Length); }
        }

        public static byte[] Export(RSACryptoServiceProvider signer, SecureString password)
        {
            if (password.Length < 12) throw new ArgumentException("备份密码至少需要 12 个字符。");
            char[] chars = Read(password);
            try
            {
                var pbe = new PbeParameters(PbeEncryptionAlgorithm.Aes256Cbc, HashAlgorithmName.SHA256, 600000);
                return signer.ExportEncryptedPkcs8PrivateKey(chars, pbe);
            }
            finally { Array.Clear(chars, 0, chars.Length); }
        }

        public static RSACryptoServiceProvider Open(byte[] data, SecureString password)
        {
            char[] chars = Read(password);
            var signer = new RSACryptoServiceProvider { PersistKeyInCsp = false };
            try
            {
                signer.ImportEncryptedPkcs8PrivateKey(chars, data, out int read);
                if (read != data.Length || signer.PublicOnly || signer.KeySize < 2048)
                    throw new CryptographicException();
                byte[] challenge = RandomNumberGenerator.GetBytes(32);
                byte[] signature = signer.SignData(challenge, HashAlgorithmName.SHA256, RSASignaturePadding.Pkcs1);
                if (!signer.VerifyData(challenge, signature, HashAlgorithmName.SHA256, RSASignaturePadding.Pkcs1))
                    throw new CryptographicException();
                return signer;
            }
            catch
            {
                signer.Dispose();
                throw;
            }
            finally { Array.Clear(chars, 0, chars.Length); }
        }
    }
}
