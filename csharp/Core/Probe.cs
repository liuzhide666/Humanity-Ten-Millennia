using System.Buffers.Binary;
using System.Numerics;

namespace CivProbe;

public static class Probe
{
    private const int Slots = 400;
    private const ulong MaxAccount = long.MaxValue;
    public const int MaxProbeBytes = (807 + 4 * 1024) * 8;

    private ref struct Reader(ReadOnlySpan<byte> input)
    {
        private ReadOnlySpan<byte> data = input;
        public readonly bool Empty => data.IsEmpty;

        public ulong Word()
        {
            if (data.Length < 8) throw new InvalidDataException("truncated word");
            var result = BinaryPrimitives.ReadUInt64LittleEndian(data);
            data = data[8..];
            return result;
        }

        public ulong Account()
        {
            var value = Word();
            if (value > MaxAccount) throw new InvalidDataException("invalid i64 account");
            return value;
        }
    }

    private sealed class Pcg64
    {
        internal UInt128 State { get; private set; }
        internal UInt128 Increment { get; }

        internal Pcg64(UInt128 entropy)
        {
            // NumPy 2.1.3 SeedSequence, default pool and one unsigned 128-bit entropy integer.
            unchecked
            {
                var pool = new uint[4];
                uint key = 0x43b0d7e5;
                uint HashMix(uint value)
                {
                    value ^= key;
                    key *= 0x931e8875u;
                    value *= key;
                    return value ^ (value >> 16);
                }

                for (int i = 0; i < pool.Length; i++)
                {
                    pool[i] = HashMix((uint)entropy);
                    entropy >>= 32;
                }
                for (int from = 0; from < pool.Length; from++)
                {
                    for (int to = 0; to < pool.Length; to++)
                    {
                        if (from == to) continue;
                        uint value = 0xca01f9ddu * pool[to] - 0x4973f715u * HashMix(pool[from]);
                        pool[to] = value ^ (value >> 16);
                    }
                }
                key = 0x8b51f9dd;
                var packed = new ulong[4];
                for (int i = 0; i < 8; i++)
                {
                    uint data = pool[i % pool.Length] ^ key;
                    key *= 0x58f38dedu;
                    data *= key;
                    packed[i / 2] |= (ulong)(data ^ (data >> 16)) << (32 * (i % 2));
                }
                Increment = (Join(packed[2], packed[3]) << 1) | 1;
                State = Increment + Join(packed[0], packed[1]);
                Advance();
            }
        }

        private void Advance()
        {
            var multiplier = Join(2_549_297_995_355_413_924, 4_865_540_595_714_422_341);
            State = unchecked(State * multiplier + Increment);
        }

        internal ulong Raw()
        {
            Advance();
            var upper = (ulong)(State >> 64);
            return BitOperations.RotateRight(upper ^ unchecked((ulong)State), (int)(upper >> 58));
        }

        internal ulong SmallPoisson(double rate)
        {
            if (rate == 0.0) return 0;
            var threshold = Math.Exp(-rate);
            var product = 1.0;
            ulong count = 0;
            while (true)
            {
                product *= (Raw() >> 11) / (double)(1UL << 53);
                if (product <= threshold) return count;
                count++;
            }
        }
    }

    private sealed class Order(ulong requested, UInt128 tie)
    {
        public ulong Requested { get; } = requested;
        public UInt128 Tie { get; } = tie;
        public UInt128 Remainder { get; set; }
        public ulong Granted { get; set; }
    }

    private static UInt128 Join(ulong upper, ulong lower) => ((UInt128)upper << 64) | lower;

    private static ulong[] Apportion(ref Reader reader)
    {
        var count = reader.Word();
        var available = reader.Account();
        if (count > 1024) throw new InvalidDataException("too many orders");
        var ids = new HashSet<ulong>();
        var orders = new Order[(int)count];
        UInt128 total = 0;
        for (int i = 0; i < orders.Length; i++)
        {
            if (!ids.Add(reader.Word())) throw new InvalidDataException("duplicate order id");
            var request = reader.Account();
            orders[i] = new Order(request, Join(reader.Word(), reader.Word()));
            total += request;
        }
        var target = UInt128.Min(total, available);
        if (target == 0) return new ulong[orders.Length];

        var left = (ulong)target;
        foreach (var order in orders)
        {
            var scaled = order.Requested * target;
            order.Granted = (ulong)(scaled / total);
            order.Remainder = scaled % total;
            left -= order.Granted;
        }
        foreach (var order in orders.OrderByDescending(o => o.Remainder).ThenBy(o => o.Tie).Take((int)left)) order.Granted++;
        return orders.Select(o => o.Granted).ToArray();
    }

    public static byte[] Evaluate(ReadOnlySpan<byte> input)
    {
        if (input.Length > MaxProbeBytes) throw new InvalidDataException("probe too large");
        var reader = new Reader(input);
        if (reader.Word() != BinaryPrimitives.ReadUInt64LittleEndian("HTMPROB1"u8)) throw new InvalidDataException("invalid probe magic");
        var low = reader.Word();
        var high = reader.Word();
        var rate = BitConverter.UInt64BitsToDouble(reader.Word());
        if (!(rate >= 0.0 && rate < 10.0)) throw new InvalidDataException("rate outside probe range");

        Span<ulong> cohorts = stackalloc ulong[Slots];
        UInt128 initialPop = 0;
        for (int i = 0; i < Slots; i++)
        {
            cohorts[i] = reader.Account();
            initialPop += cohorts[i];
        }
        if (initialPop > MaxAccount) throw new InvalidDataException("population overflow");
        UInt128 survivors = 0;
        for (int i = 0; i < Slots; i++)
        {
            var deaths = reader.Account();
            if (deaths > cohorts[i]) throw new InvalidDataException("deaths exceed cohort");
            cohorts[i] -= deaths;
            survivors += cohorts[i];
        }
        var births = reader.Account();
        var finalPop = survivors + births;
        if ((initialPop == 0 && births != 0) || finalPop > MaxAccount) throw new InvalidDataException("invalid births");
        var allocations = Apportion(ref reader);
        if (!reader.Empty) throw new InvalidDataException("trailing probe data");

        var rng = new Pcg64(Join(high, low));
        var result = new byte[(417 + allocations.Length) * 8];
        int offset = 8;
        "HTMRES01"u8.CopyTo(result);
        void Append(ulong number)
        {
            BinaryPrimitives.WriteUInt64LittleEndian(result.AsSpan(offset), number);
            offset += 8;
        }
        void AppendWide(UInt128 number)
        {
            BinaryPrimitives.WriteUInt128LittleEndian(result.AsSpan(offset), number);
            offset += 16;
        }
        AppendWide(rng.State);
        AppendWide(rng.Increment);
        for (int i = 0; i < 8; i++) Append(rng.Raw());
        Append(rng.SmallPoisson(rate));
        AppendWide(rng.State);
        Append(births);
        for (int i = 0; i < Slots - 2; i++) Append(cohorts[i]);
        Append(cohorts[398] + cohorts[399]);
        Append((ulong)finalPop);
        foreach (var allocation in allocations) Append(allocation);
        return result;
    }
}
