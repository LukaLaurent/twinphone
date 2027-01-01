using System;
using System.Collections.Generic;
using System.Drawing;
using System.Text;

namespace Twinphone
{
    internal static class Qr
    {
        private static readonly int[] EccPerBlock = { 0, 10, 16, 26, 18, 24, 16, 18, 22, 22, 26 };
        private static readonly int[] Blocks = { 0, 1, 1, 1, 2, 2, 4, 4, 4, 5, 5 };

        private static int RawModules(int ver)
        {
            int r = (16 * ver + 128) * ver + 64;
            if (ver >= 2)
            {
                int align = ver / 7 + 2;
                r -= (25 * align - 10) * align - 55;
                if (ver >= 7) r -= 36;
            }
            return r;
        }

        private static int DataWords(int ver) { return RawModules(ver) / 8 - EccPerBlock[ver] * Blocks[ver]; }

        public static bool[,] Encode(string text)
        {
            byte[] data = Encoding.UTF8.GetBytes(text);
            int ver = 1;
            while (true)
            {
                if (ver > 10) throw new ArgumentException("Text too long");
                int bits = 4 + (ver < 10 ? 8 : 16) + data.Length * 8;
                if (bits <= DataWords(ver) * 8) break;
                ver++;
            }
            List<bool> bb = new List<bool>();
            Append(bb, 4, 4);
            Append(bb, data.Length, ver < 10 ? 8 : 16);
            foreach (byte b in data) Append(bb, b, 8);
            int cap = DataWords(ver) * 8;
            Append(bb, 0, Math.Min(4, cap - bb.Count));
            Append(bb, 0, (8 - bb.Count % 8) % 8);
            for (int pad = 0xEC; bb.Count < cap; pad ^= 0xEC ^ 0x11) Append(bb, pad, 8);
            byte[] words = new byte[bb.Count / 8];
            for (int i = 0; i < bb.Count; i++) if (bb[i]) words[i >> 3] |= (byte)(1 << (7 - (i & 7)));
            return new Builder(ver, Interleave(ver, words)).Result();
        }

        private static void Append(List<bool> bb, int value, int len)
        {
            for (int i = len - 1; i >= 0; i--) bb.Add(((value >> i) & 1) != 0);
        }

        private static byte[] Interleave(int ver, byte[] data)
        {
            int blocks = Blocks[ver], ecc = EccPerBlock[ver], raw = RawModules(ver) / 8;
            int shortCount = blocks - raw % blocks, shortLen = raw / blocks;
            byte[] div = Divisor(ecc);
            byte[][] all = new byte[blocks][];
            for (int i = 0, k = 0; i < blocks; i++)
            {
                int len = shortLen - ecc + (i < shortCount ? 0 : 1);
                byte[] dat = new byte[len];
                Array.Copy(data, k, dat, 0, len);
                k += len;
                byte[] block = new byte[shortLen + 1];
                Array.Copy(dat, block, len);
                Array.Copy(Remainder(dat, div), 0, block, block.Length - ecc, ecc);
                all[i] = block;
            }
            byte[] result = new byte[raw];
            for (int i = 0, k = 0; i < all[0].Length; i++)
                for (int j = 0; j < blocks; j++)
                    if (i != shortLen - ecc || j >= shortCount) result[k++] = all[j][i];
            return result;
        }

        private static byte[] Divisor(int degree)
        {
            byte[] r = new byte[degree];
            r[degree - 1] = 1;
            int root = 1;
            for (int i = 0; i < degree; i++)
            {
                for (int j = 0; j < degree; j++)
                {
                    r[j] = Mul(r[j], root);
                    if (j + 1 < degree) r[j] ^= r[j + 1];
                }
                root = Mul(root, 2);
            }
            return r;
        }

        private static byte[] Remainder(byte[] data, byte[] div)
        {
            byte[] r = new byte[div.Length];
            foreach (byte b in data)
            {
                int f = b ^ r[0];
                Array.Copy(r, 1, r, 0, r.Length - 1);
                r[r.Length - 1] = 0;
                for (int i = 0; i < r.Length; i++) r[i] ^= Mul(div[i], f);
            }
            return r;
        }

        private static byte Mul(int x, int y)
        {
            int z = 0;
            for (int i = 7; i >= 0; i--)
            {
                z = (z << 1) ^ ((z >> 7) * 0x11D);
                z ^= ((y >> i) & 1) * x;
            }
            return (byte)z;
        }

        private sealed class Builder
        {
            private readonly int ver, size;
            private readonly bool[,] m, fixedCell;

            public Builder(int ver, byte[] words)
            {
                this.ver = ver;
                size = ver * 4 + 17;
                m = new bool[size, size];
                fixedCell = new bool[size, size];
                Patterns();
                Data(words);
                int best = 0, low = int.MaxValue;
                for (int i = 0; i < 8; i++)
                {
                    Mask(i);
                    FormatBits(i);
                    int p = Penalty();
                    if (p < low) { low = p; best = i; }
                    Mask(i);
                }
                Mask(best);
                FormatBits(best);
            }

            public bool[,] Result() { return m; }

            private void Set(int x, int y, bool on) { m[x, y] = on; fixedCell[x, y] = true; }

            private void Patterns()
            {
                for (int i = 0; i < size; i++) { Set(6, i, i % 2 == 0); Set(i, 6, i % 2 == 0); }
                Finder(3, 3); Finder(size - 4, 3); Finder(3, size - 4);
                int[] pos = Align();
                for (int i = 0; i < pos.Length; i++)
                    for (int j = 0; j < pos.Length; j++)
                    {
                        if ((i == 0 && j == 0) || (i == 0 && j == pos.Length - 1) || (i == pos.Length - 1 && j == 0)) continue;
                        for (int dy = -2; dy <= 2; dy++)
                            for (int dx = -2; dx <= 2; dx++) Set(pos[i] + dx, pos[j] + dy, Math.Max(Math.Abs(dx), Math.Abs(dy)) != 1);
                    }
                FormatBits(0);
                if (ver < 7) return;
                int rem = ver;
                for (int i = 0; i < 12; i++) rem = (rem << 1) ^ ((rem >> 11) * 0x1F25);
                int bits = ver << 12 | rem;
                for (int i = 0; i < 18; i++)
                {
                    bool on = ((bits >> i) & 1) != 0;
                    int a = size - 11 + i % 3, b = i / 3;
                    Set(a, b, on); Set(b, a, on);
                }
            }

            private int[] Align()
            {
                if (ver == 1) return new int[0];
                int n = ver / 7 + 2, step = (ver * 8 + n * 3 + 5) / (n * 4 - 4) * 2;
                int[] r = new int[n];
                r[0] = 6;
                for (int i = n - 1, p = size - 7; i >= 1; i--, p -= step) r[i] = p;
                return r;
            }

            private void Finder(int x, int y)
            {
                for (int dy = -4; dy <= 4; dy++)
                    for (int dx = -4; dx <= 4; dx++)
                    {
                        int d = Math.Max(Math.Abs(dx), Math.Abs(dy)), xx = x + dx, yy = y + dy;
                        if (xx >= 0 && xx < size && yy >= 0 && yy < size) Set(xx, yy, d != 2 && d != 4);
                    }
            }

            private void FormatBits(int mask)
            {
                int data = mask, rem = data;
                for (int i = 0; i < 10; i++) rem = (rem << 1) ^ ((rem >> 9) * 0x537);
                int bits = (data << 10 | rem) ^ 0x5412;
                Func<int, bool> b = delegate(int i) { return ((bits >> i) & 1) != 0; };
                for (int i = 0; i <= 5; i++) Set(8, i, b(i));
                Set(8, 7, b(6)); Set(8, 8, b(7)); Set(7, 8, b(8));
                for (int i = 9; i < 15; i++) Set(14 - i, 8, b(i));
                for (int i = 0; i < 8; i++) Set(size - 1 - i, 8, b(i));
                for (int i = 8; i < 15; i++) Set(8, size - 15 + i, b(i));
                Set(8, size - 8, true);
            }

            private void Data(byte[] words)
            {
                int i = 0;
                for (int right = size - 1; right >= 1; right -= 2)
                {
                    if (right == 6) right = 5;
                    for (int v = 0; v < size; v++)
                        for (int j = 0; j < 2; j++)
                        {
                            int x = right - j;
                            bool up = ((right + 1) & 2) == 0;
                            int y = up ? size - 1 - v : v;
                            if (fixedCell[x, y] || i >= words.Length * 8) continue;
                            m[x, y] = ((words[i >> 3] >> (7 - (i & 7))) & 1) != 0;
                            i++;
                        }
                }
            }

            private void Mask(int k)
            {
                for (int y = 0; y < size; y++)
                    for (int x = 0; x < size; x++)
                    {
                        if (fixedCell[x, y]) continue;
                        bool flip;
                        switch (k)
                        {
                            case 0: flip = (x + y) % 2 == 0; break;
                            case 1: flip = y % 2 == 0; break;
                            case 2: flip = x % 3 == 0; break;
                            case 3: flip = (x + y) % 3 == 0; break;
                            case 4: flip = (x / 3 + y / 2) % 2 == 0; break;
                            case 5: flip = x * y % 2 + x * y % 3 == 0; break;
                            case 6: flip = (x * y % 2 + x * y % 3) % 2 == 0; break;
                            default: flip = ((x + y) % 2 + x * y % 3) % 2 == 0; break;
                        }
                        if (flip) m[x, y] = !m[x, y];
                    }
            }

            private int Penalty()
            {
                int p = 0, dark = 0;
                for (int pass = 0; pass < 2; pass++)
                    for (int a = 0; a < size; a++)
                    {
                        int run = 0;
                        bool last = false;
                        for (int b = 0; b < size; b++)
                        {
                            bool c = pass == 0 ? m[b, a] : m[a, b];
                            if (b > 0 && c == last) run++; else { run = 1; last = c; }
                            if (run == 5) p += 3; else if (run > 5) p++;
                            if (pass == 0 && c) dark++;
                        }
                    }
                for (int y = 0; y < size - 1; y++)
                    for (int x = 0; x < size - 1; x++)
                        if (m[x, y] == m[x + 1, y] && m[x, y] == m[x, y + 1] && m[x, y] == m[x + 1, y + 1]) p += 3;
                return p + Math.Abs(dark * 20 - size * size * 10) / (size * size) * 10;
            }
        }

        public static void Draw(Graphics g, Rectangle r, string text)
        {
            bool[,] q = Encode(text);
            int n = q.GetLength(0), unit = Math.Max(1, Math.Min(r.Width, r.Height) / (n + 8));
            int x0 = r.X + (r.Width - n * unit) / 2, y0 = r.Y + (r.Height - n * unit) / 2;
            using (SolidBrush br = new SolidBrush(Theme.Charcoal))
                for (int y = 0; y < n; y++)
                    for (int x = 0; x < n; x++)
                        if (q[x, y]) g.FillRectangle(br, x0 + x * unit, y0 + y * unit, unit, unit);
        }
    }
}
