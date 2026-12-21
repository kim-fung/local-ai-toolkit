using System;
using System.Collections.Generic;
using System.Linq;

record Document(string Id, int Revision, string Text);
record Probe(string Expected, string Text);

static class Fixtures
{
    // Frozen before scoring. Equal weight hybrid; no fitting on these queries.
    public const double LexicalFloor = .25, SemanticFloor = .45, HybridFloor = .35;
    static readonly string[] Sites = ["Birch", "Cedar", "Maple", "Pine", "Willow", "Oak"];
    static readonly string[] Notices = [
        "Collect a temporary entry badge at reception. Bring photo identification.",
        "Replace a missing employee card at security. Report the loss immediately.",
        "Reserve a conference room using the shared calendar. Include the meeting duration.",
        "Reserve a quiet desk using the floor plan. Select an available window seat.",
        "Return borrowed laptops to the equipment counter. Include the power adapter.",
        "Request a spare laptop charger from the help desk. Check the connector first.",
        "Remove jammed paper through the rear printer door. Turn off the printer first.",
        "Replace empty printer toner at the supply cabinet. Recycle the old cartridge.",
        "Charge electric vehicles in the basement garage. Unplug after two hours.",
        "Park bicycles beside the east gate. Secure the frame with a lock.",
        "Apply for a visitor parking permit online. Enter the license plate number.",
        "Claim business travel expenses with itemized receipts. Submit within thirty days.",
        "Book rail tickets through the travel office. Choose a refundable fare.",
        "Report a leaking faucet to maintenance. Give the restroom location.",
        "Request heating repairs from facilities. Include the current room temperature.",
        "Pick up incoming parcels at the mail room. Show the delivery notification.",
        "Send outgoing packages from the loading dock. Attach a prepaid shipping label.",
        "Find first aid supplies near the elevators. Notify staff after using bandages.",
        "Use the west stairs during a fire alarm. Assemble outside the courtyard.",
        "Order vegetarian lunches from the cafeteria. Place orders before noon."
    ];

    public static Document[] Generate()
    {
        var docs = (from site in Sites from i in Enumerable.Range(0, Notices.Length)
                    select new Document($"{site}-{i:D2}", 1, $"{site} campus. {Notices[i]}")).ToList();
        docs.Add(docs[0] with { Id = "Z-copy" });
        return docs.ToArray();
    }

    // Explicit intent labels, independent of retrieval scores. Rotate across three sites per intent.
    static readonly string[] Questions = [
        "Where can a guest get a short term pass at SITE?",
        "I lost my staff ID at SITE. Who replaces it?",
        "How do I book meeting space at SITE?",
        "Can I choose a workstation near a window at SITE?",
        "Where do I take my loaner computer back at SITE?",
        "I need another power cord for my notebook at SITE.",
        "Paper stuck in the SITE printer. What should I open?",
        "The SITE printer needs a fresh cartridge.",
        "Where can I plug in my electric car at SITE?",
        "Where are the bike racks at SITE?",
        "My guest needs to park a car at SITE.",
        "How do I get paid back for a work trip at SITE?",
        "Who arranges train journeys at SITE?",
        "The bathroom tap at SITE is dripping.",
        "My SITE office is too cold. Who can fix the heat?",
        "Where do I collect my delivery at SITE?",
        "I need to ship a box from SITE.",
        "Where can I get a bandage at SITE?",
        "Which exit should I use to evacuate SITE during a fire?",
        "When should I request a meat free meal at SITE?"
    ];
    static readonly string[] Negatives = [
        "How far is the moon?", "How do I bake bread?", "Where can I learn Italian?",
        "When is the next solar eclipse?", "What is the exchange rate?",
        "What is the Birch cafeteria menu for tomorrow?", "Does Cedar have a swimming pool?",
        "How much is a Maple parking fine?", "Which laptop brand does Pine buy?",
        "What time does Willow reception close?", "Does Oak offer dental insurance?",
        "Can I bring a dog to the Birch office?"
    ];
    public static Probe[] HeldOut() =>
        (from i in Enumerable.Range(0, Questions.Length) from j in Enumerable.Range(0, 3)
         let site = Sites[(i + j * 2) % Sites.Length]
         select new Probe($"{site}-{i:D2}", Questions[i].Replace("SITE", site)))
        .Concat(Negatives.Select(text => new Probe(null, text))).ToArray();
}
