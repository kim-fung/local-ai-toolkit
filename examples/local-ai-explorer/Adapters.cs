using System;
using System.Collections.Generic;
using System.Diagnostics;
using System.IO;
using System.Linq;
using System.Runtime.InteropServices;
using System.Text;
using System.Text.Json;
using System.Threading;
using System.Threading.Tasks;

namespace Desk;

sealed record Adapter(string Kind,string Name,uint Vendor,uint Device,bool Hardware)
{
    // 0x1414/0x8C is the adapter Windows offers when there is no real GPU.
    public bool Real => Hardware && !(Vendor==0x1414 && Device==0x8C);
}

// Lists display and compute adapters with DXCore. Nothing is run on them.
static class Adapters
{
    static readonly Guid Gpu = new("b69eb219-3ded-4464-979f-a00bd4687006"), Npu = new("d46140c4-add7-451b-9e56-06fe8c3b58ed"),
        Graphics11 = new("8c47866b-7583-450d-f0f0-6bada895af4b"), Graphics12 = new("0c9ece4d-2f6e-4f01-8c96-e89e331b47b1"),
        Compute12 = new("248e2800-a793-4724-abaa-23a6de1be090"), Learning12 = new("b71b0d41-1088-422f-a27c-0250b7d3a988");

    public static async Task<Adapter[]> Ask(CancellationToken lifetime)
    {
        using var limit = CancellationTokenSource.CreateLinkedTokenSource(lifetime);
        limit.CancelAfter(TimeSpan.FromSeconds(20));
        var info = new ProcessStartInfo(Environment.ProcessPath!,"--list-adapters");
        var raw = await Task.Run(()=>Semantic.Communicate(info,"{}",limit.Token,o=>Semantic.Drain(o,limit.Token)),limit.Token);
        return JsonSerializer.Deserialize<Adapter[]>(raw) ?? throw new InvalidDataException();
    }

    public static int Child()
    {
        try
        {
            if (Console.OpenStandardInput().ReadByte()!=1) return 2;
            using var output = Console.OpenStandardOutput();
            output.Write(Encoding.UTF8.GetBytes(JsonSerializer.Serialize(List())));
            return 0;
        }
        catch (Exception) { return 1; }
    }

    static Adapter[] List()
    {
        Marshal.ThrowExceptionForHR(DXCoreCreateAdapterFactory(typeof(IFactory).GUID,out var factory));
        var found = new Dictionary<long,Adapter>();
        // Older Windows builds do not know the GPU and NPU labels, so ask for capabilities too.
        foreach (var label in new[]{Gpu,Npu,Graphics11,Graphics12,Compute12,Learning12})
        {
            if (factory.CreateAdapterList(1,[label],typeof(IList).GUID,out var list)<0) continue;
            for (uint i=0; i<list.GetAdapterCount(); i++)
            {
                if (list.GetAdapter(i,typeof(IAdapter).GUID,out var adapter)<0) continue;
                var id = BitConverter.ToInt64(Read(adapter,0,8));
                if (found.ContainsKey(id)) continue;
                var parts = Read(adapter,3,16);
                var kind = adapter.IsAttributeSupported(Npu) ? "NPU"
                    : new[]{Gpu,Graphics11,Graphics12}.Any(a=>adapter.IsAttributeSupported(a)) ? "GPU" : "Other";
                adapter.GetPropertySize(2,out var length);
                found[id] = new(kind,Encoding.UTF8.GetString(Read(adapter,2,(int)Math.Min(length,512))).TrimEnd('\0'),
                    BitConverter.ToUInt32(parts,0),BitConverter.ToUInt32(parts,4),Read(adapter,11,1)[0]!=0);
            }
        }
        return [.. found.Values];
    }

    // Property numbers come from DXCoreAdapterProperty: 0 LUID, 2 description, 3 hardware ID, 11 is hardware.
    static byte[] Read(IAdapter adapter,uint property,int size)
    {
        var data = new byte[size];
        return adapter.GetProperty(property,(nuint)size,data)<0 ? new byte[size] : data;
    }

    [DllImport("dxcore.dll",ExactSpelling=true)]
    [DefaultDllImportSearchPaths(DllImportSearchPath.System32)]
    static extern int DXCoreCreateAdapterFactory(in Guid type,out IFactory factory);

    [ComImport, Guid("78ee5945-c36e-4b13-a669-005dd11c0f06"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
    interface IFactory
    {
        [PreserveSig] int CreateAdapterList(uint count,[MarshalAs(UnmanagedType.LPArray)] Guid[] labels,in Guid type,out IList list);
    }

    [ComImport, Guid("526c7776-40e9-459b-b711-f32ad76dfc28"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
    interface IList
    {
        [PreserveSig] int GetAdapter(uint index,in Guid type,out IAdapter adapter);
        [PreserveSig] uint GetAdapterCount();
    }

    [ComImport, Guid("f0db4c7f-fe5a-42a2-bd62-f2a6cf6fc83e"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
    interface IAdapter
    {
        [PreserveSig] [return: MarshalAs(UnmanagedType.I1)] bool IsValid();
        [PreserveSig] [return: MarshalAs(UnmanagedType.I1)] bool IsAttributeSupported(in Guid label);
        [PreserveSig] [return: MarshalAs(UnmanagedType.I1)] bool IsPropertySupported(uint property);
        [PreserveSig] int GetProperty(uint property,nuint size,[Out,MarshalAs(UnmanagedType.LPArray)] byte[] data);
        [PreserveSig] int GetPropertySize(uint property,out nuint size);
    }
}
