using System;
using System.Collections.Generic;
using System.IO;
using System.Linq;
using System.Runtime.InteropServices;
using System.Text;
using System.Text.Json;
using System.Text.RegularExpressions;
using Microsoft.ML.OnnxRuntime;
using Microsoft.ML.OnnxRuntime.Tensors;

static class Caption
{
    const int Size = 224, End = 50256;
    static void Require(bool valid, string reason)
    {
        if (!valid) throw new InvalidDataException(reason);
    }

    static int Pixel(int x, int y, bool clock)
    {
        if (clock)
        {
            double radius = Math.Sqrt(x*x + y*y);
            if (radius > 98) return 0xd7cbb7;
            double angle = Math.Atan2(y,x);
            bool tick = radius > 73 && Math.Cos(angle*12) > 0.96;
            bool hand = (Math.Abs(x) < 3 && y < 0 && y > -65) || (Math.Abs(y) < 4 && x > 0 && x < 48);
            return radius > 87 || radius < 7 || hand || tick ? 0x141414 : 0xfafafa;
        }
        // Octagonal traffic sign, pole and block lettering against the sky.
        y += 18;
        int edge = Math.Max(Math.Max(Math.Abs(x),Math.Abs(y)),(int)((Math.Abs(x)+Math.Abs(y))/Math.Sqrt(2)));
        if (edge > 83) return y > 0 && Math.Abs(x) < 7 ? 0x707070 : 0x73b6ee;
        string[] text = {"1111011110111101110","1000000100100101001","1111000100100101110","0001000100100101000","1111000100111101000"};
        bool letter = x >= -57 && x < 57 && y >= -20 && y < 20 && text[(y+20)/8][(x+57)/6]=='1';
        return letter || (edge > 75 && edge < 82) ? 0xffffff : 0xd71116;
    }

    static float Channel(int rgb, int c) => (((rgb >> (16-8*c)) & 255) / 255f - .5f) / .5f;
    static DenseTensor<float> Image(bool clock)
    {
        var data = new DenseTensor<float>(new[] {1,3,Size,Size});
        for (int y=0; y<Size; y++)
        for (int x=0; x<Size; x++)
        {
            int rgb = Pixel(x-112,y-112,clock);
            for (int c=0; c<3; c++) data[0,c,y,x] = Channel(rgb,c);
        }
        return data;
    }

    // GPT-2 maps bytes outside printable ranges to consecutive code points from U+0100.
    static string Decode(string pieces)
    {
        var inverse = new Dictionary<char,byte>();
        int next = 256;
        for (int i=0; i<256; i++)
            inverse[(char)(i is >=33 and <=126 or >=161 and <=172 or >=174 and <=255 ? i : next++)] = (byte)i;
        return new UTF8Encoding(false,true).GetString(pieces.Select(c => inverse[c]).ToArray()).Trim();
    }

    static int Best(ReadOnlySpan<float> scores)
    {
        Require(scores.Length > 0,"empty scores");
        int best = 0;
        for (int i=0; i<scores.Length; i++)
        {
            Require(float.IsFinite(scores[i]),"nonfinite logit");
            if (scores[i] > scores[best]) best = i;
        }
        return best;
    }

    static string Generate(InferenceSession encoder, InferenceSession decoder, string[] vocab, DenseTensor<float> image)
    {
        using var features = encoder.Run(new[] {NamedOnnxValue.CreateFromTensor("pixel_values",image)});
        var state = features.Single(f => f.Name=="last_hidden_state").AsTensor<float>();
        Require(state.Dimensions.SequenceEqual(new[] {1,197,768}),"encoder shape");
        var ids = new List<long> {End};
        var pieces = new StringBuilder();
        while (ids.Count <= 24)
        {
            var tokens = new DenseTensor<long>(ids.ToArray(),new[] {1,ids.Count});
            using var outputs = decoder.Run(new[] {
                NamedOnnxValue.CreateFromTensor("input_ids",tokens),
                NamedOnnxValue.CreateFromTensor("encoder_hidden_states",state)
            },new[] {"logits"});
            var logits = outputs.Single().AsTensor<float>();
            Require(logits.Dimensions.SequenceEqual(new[] {1,ids.Count,End+1}),"decoder shape");
            int id = Best(logits.ToDenseTensor().Buffer.Span[^(End+1)..]);
            if (id == End) return Decode(pieces.ToString());
            ids.Add(id);
            pieces.Append(vocab[id]);
        }
        throw new InvalidDataException("no EOS within 24 steps");
    }

    static bool Hit(string caption, bool clock)
    {
        bool Has(string pattern) => Regex.IsMatch(caption,pattern,RegexOptions.IgnoreCase | RegexOptions.CultureInvariant);
        bool time = Has(@"\bclock\b"), sign = Has(@"\bstop sign\b");
        return clock ? time && !sign : sign && !time && Has(@"\bred\b") && Has(@"\bblue\b");
    }

    static int Main(string[] args)
    {
        try
        {
            Require(Channel(0xff8000,0)==1 && Channel(0xff8000,2)==-1 && Math.Abs(Channel(0xff8000,1)-1f/255)<1e-6,"RGB normalization");
            Require(Image(false)[0,2,0,0]==Channel(0x73b6ee,2),"channel order");
            Require(Decode("aĠcafÃ©") == "a café" && Best(new float[]{-5,-1,-1})==1,"token controls");
            const string example = "red stop sign against blue";
            Require(Hit("a clock",true) && !Hit("clockwise",true) && !Hit("a clock",false)
                && Hit(example,false) && !Hit(example,true) && !Hit("stop sign",false),"content controls");
            Console.WriteLine("PASS: synthetic RGB, byte decoding, greedy selection and content controls");
            if (args.SequenceEqual(new[]{"guards"})) return 0;
            Require(args.SequenceEqual(new[]{"real"}),"unknown mode");
            byte[] Read(string name) => File.ReadAllBytes(Path.Combine(AppContext.BaseDirectory,name));
            var mapping = JsonSerializer.Deserialize<Dictionary<string,int>>(Read("vocab.json"));
            var vocab = mapping.OrderBy(p=>p.Value).Select(p=>p.Key).ToArray();
            Require(vocab.Length==End+1 && vocab[End]=="<|endoftext|>" && vocab[257]=="Ġa" && vocab.Select((s,i)=>mapping[s]==i).All(b=>b),"GPT-2 vocabulary");
            var native = NativeLibrary.Load(Path.Combine(AppContext.BaseDirectory,"onnxruntime.dll"));
            NativeLibrary.SetDllImportResolver(typeof(OrtEnv).Assembly,(name,_,_)=>name is "onnxruntime" or "onnxruntime.dll" ? native : IntPtr.Zero);
            var env = OrtEnv.Instance();
            env.DisableTelemetryEvents();
            Require(env.GetVersionString()=="1.28.3","ORT version");
            using var options = new SessionOptions {IntraOpNumThreads=2, InterOpNumThreads=1};
            options.AppendExecutionProvider_CPU();
            using var encoder = new InferenceSession(Read("encoder_model_quantized.onnx"),options);
            using var decoder = new InferenceSession(Read("decoder_model_quantized.onnx"),options);
            int hits = 0;
            foreach (bool clock in new[]{true,false})
            {
                string caption = Generate(encoder,decoder,vocab,Image(clock));
                Console.WriteLine($"{(clock ? "clock" : "stop sign")}: {caption}");
                if (Hit(caption,clock)) hits++;
            }
            Console.WriteLine($"Content hits: {hits}/2");
            return hits==2 ? 0 : 1;
        }
        catch (Exception ex) { Console.Error.WriteLine(ex.Message); return 1; }
    }
}
