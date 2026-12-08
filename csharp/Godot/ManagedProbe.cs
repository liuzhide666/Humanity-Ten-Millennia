using System.IO;
using CivProbe;
using Godot;

public partial class ManagedProbe : Node
{
    public byte[] evaluate_probe(byte[] input)
    {
        try
        {
            return Probe.Evaluate(input);
        }
        catch (InvalidDataException error)
        {
            GD.PushError($"Civilization probe: {error.Message}");
            return [];
        }
    }
}
