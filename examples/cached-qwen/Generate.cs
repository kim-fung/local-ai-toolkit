using System;
using System.Collections.Generic;
using System.Diagnostics;
using System.IO;
using System.Linq;
using Microsoft.ML.OnnxRuntime;

internal static class Generate
{
    private const int Limit=64;
    private static readonly (string Name,string Request)[] Fixtures = [
        ("copy", "Write only the word MAPLE. No punctuation."),
        ("garden", "Summarize all decisions and open questions in one sentence. Note: Mira chose tulips for April. The team rejected roses. Delivery date is open."),
        ("orbit", "Summarize all decisions and open questions in one sentence. Note: Mina postponed the satellite test. June 8 is proposed, not confirmed.")
    ];

    public static int Run(InferenceSession session, Tokenizer tokenizer, int width)
    {
        bool exact=false;
        foreach (var fixture in Fixtures)
        {
            var (text,count,first,total)=Complete(session,tokenizer,width,fixture.Request);
            Console.WriteLine(FormattableString.Invariant($"{fixture.Name} generated={count} firstMs={first:F1} totalMs={total:F1} | {text}"));
            if(fixture.Name=="copy") exact=text=="MAPLE";
        }
        Console.WriteLine($"Completed three synthetic generations; exact copy={exact}. Review summaries separately.");
        return exact ? 0 : 1;
    }

    public static (string Text,int Count,double FirstMs,double TotalMs) Complete(
        InferenceSession session, Tokenizer tokenizer, int width, string request, Action<string> provisional=null)
    {
        string[] state=session.InputMetadata.Keys.Where(n=>n.StartsWith("past_key_values.",StringComparison.Ordinal)).ToArray();
        string[] outputs=["logits", ..state.Select(n=>n.Replace("past_key_values.","present."))];
        bool positions=session.InputMetadata.ContainsKey("position_ids");
        if (state.Length==0 || session.InputMetadata.Count!=state.Length+(positions?3:2) ||
            !outputs.All(session.OutputMetadata.ContainsKey) || session.OutputMetadata.Count!=outputs.Length ||
            session.OutputMetadata["logits"].ElementType!=typeof(float) || session.OutputMetadata["logits"].Dimensions[^1]!=width)
            throw new InvalidDataException("Unsupported decoder");
        using (var options=new RunOptions())
        {
            var input=tokenizer.Format(request);
            var watch=Stopwatch.StartNew();
            var answer=new List<int>();
            long offset=0;
            double first=0;
            var initial=new List<OrtValue>();
            IDisposableReadOnlyCollection<OrtValue> previous=null;
            try
            {
                foreach (var name in state)
                {
                    var meta=session.InputMetadata[name];
                    var dims=meta.Dimensions.Select(v=>(long)v).ToArray();
                    if(meta.ElementType!=typeof(float) || dims[0]!=-1 || dims.Length is <3 or >4) throw new InvalidDataException();
                    dims[0]=1;
                    if(name.EndsWith(".key") || name.EndsWith(".value"))
                    {
                        if(dims.Length!=4 || dims[2]!=-1) throw new InvalidDataException();
                        dims[2]=0;
                    }
                    else if(!name.EndsWith(".conv_state") && !name.EndsWith(".recurrent_state")) throw new InvalidDataException();
                    if(dims.Any(v=>v<0 || v>8192))throw new InvalidDataException();
                    long count=dims.Aggregate(1L,(a,b)=>checked(a*b));
                    if(count>1048576)throw new InvalidDataException();
                    initial.Add(OrtValue.CreateTensorValueFromMemory(new float[count],dims));
                }
                for(int step=0;step<Limit;step++)
                {
                    if(watch.Elapsed.TotalSeconds>90)throw new TimeoutException();
                    using var tokens=OrtValue.CreateTensorValueFromMemory(input,[1,input.Length]);
                    var maskValues=Enumerable.Repeat(1L,checked((int)offset+input.Length)).ToArray();
                    using var mask=OrtValue.CreateTensorValueFromMemory(maskValues,[1,maskValues.Length]);
                    using var pos=positions?OrtValue.CreateTensorValueFromMemory(
                        Enumerable.Range(0,input.Length).Select(i=>offset+i).ToArray(),[1,input.Length]):null;
                    var feeds=new Dictionary<string,OrtValue>{{"input_ids",tokens},{"attention_mask",mask}};
                    if(positions)feeds.Add("position_ids",pos);
                    for(int i=0;i<state.Length;i++) feeds.Add(state[i], previous==null?initial[i]:previous[i+1]);
                    var result=session.Run(options,feeds,outputs);
                    var last=previous;
                    previous=result;
                    last?.Dispose();
                    if(watch.Elapsed.TotalSeconds>90)throw new TimeoutException();
                    var shape=result[0].GetTensorTypeAndShape().Shape;
                    if (shape.Length!=3 || shape[0]!=1 || (shape[1]!=1 && shape[1]!=input.Length) || shape[2]!=width)
                        throw new InvalidDataException("Unexpected logits shape");
                    var logits=result[0].GetTensorDataAsSpan<float>();
                    if(logits.Length<width || logits.Length%width!=0)throw new InvalidDataException();
                    var row=logits[^width..];
                    int best=-1;
                    for(int j=0;j<width;j++)
                    {
                        if(!float.IsFinite(row[j]))throw new InvalidDataException();
                        if(best<0 || row[j]>row[best])best=j;
                    }
                    if(step==0) first=watch.Elapsed.TotalMilliseconds;
                    if(tokenizer.Stop(best))break;
                    answer.Add(best);
                    provisional?.Invoke(tokenizer.Decode(answer));
                    offset+=input.Length;
                    input=[best];
                }
            }
            finally
            {
                previous?.Dispose();
                foreach(var item in initial)item.Dispose();
            }
            if(answer.Count==Limit)throw new InvalidDataException("Incomplete generation");
            string text=tokenizer.Decode(answer);
            if(watch.Elapsed.TotalSeconds>90)throw new TimeoutException();
            return (text,answer.Count,first,watch.Elapsed.TotalMilliseconds);
        }
    }
}
