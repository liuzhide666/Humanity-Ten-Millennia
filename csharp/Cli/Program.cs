using CivProbe;

try
{
    if (args.Length != 3 || args[0] != "--probe") throw new ArgumentException("usage: civ-probe --probe INPUT OUTPUT");
    using var source = File.OpenRead(args[1]);
    if (source.Length > Probe.MaxProbeBytes) throw new InvalidDataException("probe too large");
    var input = new byte[(int)source.Length];
    source.ReadExactly(input);
    if (source.ReadByte() != -1) throw new InvalidDataException("trailing input");
    var result = Probe.Evaluate(input);
    using var output = File.Open(args[2], FileMode.CreateNew);
    output.Write(result);
    return 0;
}
catch (Exception error) when (error is ArgumentException or IOException or InvalidDataException or UnauthorizedAccessException)
{
    Console.Error.WriteLine($"probe: {error.Message}");
    return 2;
}
