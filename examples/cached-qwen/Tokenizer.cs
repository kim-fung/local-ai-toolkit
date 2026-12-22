using System;
using System.Collections.Generic;
using System.IO;
using System.Linq;
using System.Text;
using System.Text.Json;

// Restricted to the built-in ASCII fixtures. No executable templates or user prompts.
// GPT-2 byte mapping reference: Software Copyright (c) 2019 OpenAI.
// Preserve docs/gpt2-license.txt with this file. See docs/dependency-notices.md.
internal sealed class Tokenizer
{
    private readonly Dictionary<string,int> ids = new(StringComparer.Ordinal);
    private readonly Dictionary<int,string> words = new();
    private readonly Dictionary<(string,string),int> merges = new();
    private readonly Dictionary<string,int> special = new(StringComparer.Ordinal);
    private readonly char[] alphabet = new char[256];
    private readonly Dictionary<char,byte> bytes = new();
    private readonly bool thinkingTags;
    private int Start => special["<|im_start|>"];
    private int End => special["<|im_end|>"];
    public bool Stop(int token) => token == End || token == special["<|endoftext|>"];

    public Tokenizer(string path, string family)
    {
        int extra=256;
        for (int i=0;i<256;i++)
        {
            char c=(char)(i is >=33 and <=126 or >=161 and <=172 or >=174 ? i : extra++);
            alphabet[i]=c;
            bytes.Add(c,(byte)i);
        }
        using var doc=JsonDocument.Parse(File.ReadAllBytes(path));
        var root=doc.RootElement;
        var bpe=root.GetProperty("model");
        if (bpe.GetProperty("type").GetString()!="BPE") throw new InvalidDataException();
        foreach (var pair in bpe.GetProperty("vocab").EnumerateObject())
        {
            int index=pair.Value.GetInt32();
            ids.Add(pair.Name,index);
            words.Add(index,pair.Name);
        }
        foreach (var pair in bpe.GetProperty("merges").EnumerateArray())
            merges.Add((pair[0].GetString(),pair[1].GetString()),merges.Count);
        foreach (var item in root.GetProperty("added_tokens").EnumerateArray())
            special.Add(item.GetProperty("content").GetString(),item.GetProperty("id").GetInt32());
        thinkingTags=family!="qwen2";
        bool hybrid=family=="qwen3_5_text";
        int[] expected=hybrid ? [9419,1814,198,846,198,74455] : [9707,1879,198,872,198,77091];
        if (!Encode("Hello world\nuser\nassistant").SequenceEqual(expected) || Start!=(hybrid?248045:151644) || End!=Start+1)
            throw new InvalidDataException("Token identity");
    }

    // Only printable ASCII and LF reach this scanner. Keep fixture-specific
    // boundaries explicit; this is not a general Unicode pre-tokenizer.
    private static IEnumerable<string> Pieces(string text)
    {
        static bool Letter(char c) => c is >= 'A' and <= 'Z' or >= 'a' and <= 'z';
        static bool Digit(char c) => c is >= '0' and <= '9';
        static bool Mark(char c) => c > ' ' && !Letter(c) && !Digit(c);
        char At(int i) => i < text.Length ? text[i] : '\0';

        int end = 0;
        while (end < text.Length)
        {
            int start = end;
            char first = At(start);
            int suffix = 0;
            if (first == '\'')
            {
                suffix = (char.ToLowerInvariant(At(start + 1)), char.ToLowerInvariant(At(start + 2))) switch {
                    ('r' or 'v', 'e') or ('l', 'l') => 3,
                    ('s' or 't' or 'm' or 'd', _) => 2,
                    _ => 0
                };
            }
            if (suffix > 0) end += suffix;
            else if (Digit(first)) end++;
            else if (Letter(first) || (first != '\n' && Letter(At(start + 1))))
            {
                end++;
                while (Letter(At(end))) end++;
            }
            else if (Mark(first) || (first == ' ' && Mark(At(start + 1))))
            {
                end++;
                while (Mark(At(end))) end++;
                while (At(end) == '\n') end++;
            }
            else
            {
                // Keep whitespace through the final line break together. Otherwise
                // reserve one leading space for the following word or punctuation.
                int afterBreak = 0;
                while (At(end) is ' ' or '\n')
                    if (text[end++] == '\n') afterBreak = end;
                if (afterBreak > 0) end = afterBreak;
                else if (end < text.Length && end > start + 1) end--;
            }
            yield return text[start..end];
        }
    }

    private IEnumerable<int> Encode(string text)
    {
        if (text.Any(c=>c!='\n' && (c<' ' || c>'~'))) throw new InvalidDataException();
        foreach(var part in Pieces(text))
        {
            var parts=part.Select(c=>alphabet[c].ToString()).ToList();
            while(parts.Count>1)
            {
                int best=int.MaxValue, at=-1;
                for(int i=0;i+1<parts.Count;i++)
                    if (merges.TryGetValue((parts[i],parts[i+1]),out int rank) && rank<best) {best=rank; at=i;}
                if(at<0)break;
                parts[at]+=parts[at+1];
                parts.RemoveAt(at+1);
            }
            foreach(var piece in parts)yield return ids[piece];
        }
    }

    public long[] Format(string content)
    {
        var tokens=new List<int>();
        void Message(string role,string body)
        {
            tokens.Add(Start); tokens.AddRange(Encode(role+"\n"+body));
            tokens.Add(End); tokens.AddRange(Encode("\n"));
        }
        Message("system","Follow the user's instructions. Be concise. Use only the facts given.");
        Message("user",content);
        tokens.Add(Start); tokens.AddRange(Encode("assistant\n"));
        if(thinkingTags)
        {
            tokens.Add(special["<think>"]); tokens.AddRange(Encode("\n\n"));
            tokens.Add(special["</think>"]); tokens.AddRange(Encode("\n\n"));
        }
        if(tokens.Count>192)throw new InvalidDataException();
        return tokens.Select(t=>(long)t).ToArray();
    }

    public string Decode(IEnumerable<int> tokens)
    {
        var raw=tokens.SelectMany(t=>words[t]).Select(c=>bytes[c]).ToArray();
        var text=new UTF8Encoding(false,true).GetString(raw).Trim();
        if (text.Length==0 || text.Any(c=>c<' ' || c>'~'))throw new InvalidDataException("Output rejected");
        return text;
    }
}
