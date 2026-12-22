using System;
using System.Collections.Generic;
using System.IO;
using System.Linq;

// Single-threaded synthetic catalog. No external text, paths or persistent history.
sealed class Knowledge
{
    public record Notice(string Subject, int Revision, string Location, string Start)
    {
        public string Text => Location + " " + Start;
    }

    public record Evidence(Notice Source, string Attribute, int Offset, string Sentence)
    {
        public string Citation => $"[{Source.Subject}@{Source.Revision}:{Offset}-{Offset+Sentence.Length}]";
    }

    public record Question(string Subject, string Attribute)
    {
        public string Text => Attribute switch {
            "location" => $"Where is the {Subject} workshop?",
            "start" => $"When does the {Subject} workshop start?",
            "price" => $"What is the admission price for the {Subject} workshop?",
            _ => throw new InvalidDataException()
        };
    }

    readonly Dictionary<string,Notice> catalog = new()
    {
        ["garden"] = new("garden",1,"The garden workshop is in Maple Hall.","The garden workshop starts at noon."),
        ["music"] = new("music",1,"The music workshop is in Cedar Hall.","The music workshop starts at sunset."),
        ["archive"] = new("archive",1,"The archive workshop is in Willow Hall.","The archive workshop starts at dawn.")
    };
    readonly HashSet<string> approved = ["garden","music"];
    readonly List<(Evidence Span,float[] Vector)> index = new();
    readonly Func<string,float[]> encode;
    readonly Func<string,Action<string>,string> complete;
    Evidence history;
    public int Calls { get; private set; }
    public int Tokens { get; private set; }

    public Knowledge(Func<string,float[]> encode, Func<string,Action<string>,string> complete)
    {
        this.encode=encode;
        this.complete=complete;
        foreach (var doc in catalog.Values.Where(d=>approved.Contains(d.Subject)))
        {
            index.Add((new(doc,"location",0,doc.Location),encode(doc.Location)));
            index.Add((new(doc,"start",doc.Location.Length+1,doc.Start),encode(doc.Start)));
        }
    }

    public void Revoke(string subject) => approved.Remove(subject);
    public void ReviseGarden() => catalog["garden"]=catalog["garden"] with {
        Revision=2, Location="The garden workshop is in Oak Hall."
    };

    bool Current(Evidence e) => e != null && approved.Contains(e.Source.Subject) &&
        catalog.TryGetValue(e.Source.Subject,out var doc) && doc==e.Source &&
        ((e.Attribute=="location" && e.Offset==0 && e.Sentence==doc.Location) ||
         (e.Attribute=="start" && e.Offset==doc.Location.Length+1 && e.Sentence==doc.Start)) &&
        doc.Text.Substring(e.Offset,e.Sentence.Length)==e.Sentence;

    Evidence Retrieve(Question q, bool trace)
    {
        var query=encode(q.Text);
        var top=index.Where(row=>Current(row.Span))
            .Select(row=>(row.Span, Score:row.Vector.Select((x,i)=>(double)x*query[i]).Sum()))
            .OrderByDescending(row=>row.Score).ThenBy(row=>row.Span.Source.Subject,StringComparer.Ordinal)
            .FirstOrDefault();
        if (top.Span==null || !(top.Score>=0.45) || top.Span.Source.Subject!=q.Subject ||
            top.Span.Attribute!=q.Attribute) return null;
        if (trace) Console.WriteLine(FormattableString.Invariant($"MiniLM cosine={top.Score:F4}"));
        return top.Span;
    }

    string Validate(Question q, Evidence e, string answer) =>
        Current(e) && e.Source.Subject==q.Subject && e.Attribute==q.Attribute && answer==e.Sentence
            ? $"{answer} {e.Citation}" : null;

    // Only the previous verified subject can resolve a pronoun. Never replay model text.
    public string Ask(Question q, bool stream=false, bool cancel=false, Action beforePublish=null, bool trace=true)
    {
        var prior=history;
        history=null;
        Tokens=0;
        if (trace) Console.WriteLine($"Q: {q?.Text ?? "When does it start?"}");
        if (q==null && !Current(prior)) return "ABSTAIN";
        q ??= new(prior.Source.Subject,"start");
        var span=Retrieve(q,trace);
        if (!Current(span)) return "ABSTAIN";
        var prompt=$"Question: {q.Text}\nSource: {span.Sentence}\nAnswer by copying the entire source sentence exactly, including punctuation. Output only that sentence.";
        void Progress(string prefix)
        {
            Tokens++;
            if (!Current(span) || !span.Sentence.StartsWith(prefix,StringComparison.Ordinal))
                throw new InvalidDataException();
            Console.WriteLine($"PROVISIONAL (unverified): {prefix}");
            if (cancel) throw new OperationCanceledException();
        }
        try
        {
            Calls++;
            var answer=complete(prompt,stream ? Progress : null);
            if (beforePublish!=null && Validate(q,span,answer)!=null) beforePublish();
            var result=Validate(q,span,answer);
            if (result==null) return "ABSTAIN";
            history=span;
            return result;
        }
        catch (OperationCanceledException) { return "CANCELLED"; }
        catch (InvalidDataException) { return "ABSTAIN"; }
        catch (TimeoutException) { return "TIMEOUT"; }
    }
}
