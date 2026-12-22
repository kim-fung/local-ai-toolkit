using System.Linq;

record Notice(string Id, string Text);
record Probe(string Id, string Expected, string Text);
record Intent(string Split, string Key, string Notice, string Question, string Unsupported);

static class Fixtures
{
    static readonly string[] Sites = ["Amber", "Brook", "Coral", "Dune", "Elm", "Frost", "Grove", "Harbor", "Ivy", "Jade"];
    static readonly Intent[] Rows = [
        new("train", "swim", "Collect pool wristbands from the lifeguard.", "Who gives out swimming passes", "How much does a pool wristband cost"),
        new("train", "towels", "Return wet towels to the pool laundry bin.", "Where should I leave used bath sheets", "What color are the pool towels"),
        new("train", "kayak", "Reserve a single kayak at the river kiosk.", "Where can I book a one person paddling boat", "What is the kayak weight limit"),
        new("train", "vest", "Borrow a life jacket from the boathouse.", "Where do I get a flotation vest", "Do life jackets come in toddler sizes"),
        new("train", "tent", "Pitch overnight tents beside the pine trail.", "Where can I set up camp", "Are dogs allowed in tents"),
        new("train", "fire", "Buy campfire logs at the ranger station.", "Where can I purchase firewood", "What time must campfires go out"),
        new("train", "boots", "Clean hiking boots at the trail wash station.", "Where can I rinse mud off my walking shoes", "Can I rent hiking boots"),
        new("train", "map", "Pick up hiking maps at the visitor center.", "Where can I find a trail guide on paper", "Which languages are on the hiking maps"),
        new("cal", "clay", "Order pottery clay from the ceramics office.", "Where can I buy material for making pots", "How much clay fits in one bag"),
        new("cal", "kiln", "Schedule kiln firing on the ceramics calendar.", "How do I book time to fire pottery", "What temperature does the kiln reach"),
        new("cal", "paint", "Wash paint brushes in the studio sink.", "Where should I clean my painting tools", "What brand are the paint brushes"),
        new("cal", "canvas", "Store unfinished canvases on the studio drying rack.", "Where can I leave a wet painting", "Who sells blank canvases"),
        new("cal", "photo", "Develop camera film in the basement darkroom.", "Where can I process photographic negatives", "How long does film development take"),
        new("cal", "lens", "Sign out camera lenses at the photography desk.", "Where can I borrow a zoom lens", "Are camera lenses insured against theft"),
        new("cal", "sew", "Reserve sewing machines through the textile portal.", "How can I book a machine to stitch fabric", "Which sewing machines can embroider"),
        new("cal", "thread", "Put leftover thread in the textile recycling box.", "Where can I discard spare sewing thread", "Is silk thread available"),
        new("eval", "violin", "Rent violins at the string instrument counter.", "Where can I hire a fiddle", "What is the weekly violin rental rate"),
        new("eval", "piano", "Report piano tuning issues to the music technician.", "Who fixes a piano that sounds out of tune", "How many keys does the piano have"),
        new("eval", "choir", "Register for choir auditions with the conductor.", "Who signs me up to try out for the singing group", "What song is required for choir auditions"),
        new("eval", "ticket", "Collect concert tickets at the theater box office.", "Where do I pick up passes for the music show", "Can concert tickets be refunded"),
        new("eval", "costume", "Return stage costumes to the wardrobe supervisor.", "Who takes back the outfits after the play", "Can stage costumes be altered"),
        new("eval", "prop", "Label stage props with the production name.", "What should I write on theater prop tags", "Where are stage props stored"),
        new("eval", "dance", "Change into dance shoes in the ballet lobby.", "Where do I put on my ballet slippers", "Are tap dance shoes allowed"),
        new("eval", "mirror", "Report cracked rehearsal mirrors to the dance director.", "Who handles broken mirrors in the practice hall", "How tall are the rehearsal mirrors"),
        new("eval", "seed", "Collect vegetable seeds from the garden shed.", "Where can I get seeds to grow carrots", "When should I plant vegetable seeds"),
        new("eval", "compost", "Deposit garden waste in the green compost bin.", "Where should I dump grass clippings", "Can meat go in the compost bin"),
        new("eval", "water", "Fill watering cans at the greenhouse tap.", "Where can I get water for my plants", "How many liters do the watering cans hold"),
        new("eval", "tools", "Return garden tools to the locked outdoor cabinet.", "Where do I put borrowed rakes back", "Who sharpens garden tools"),
        new("eval", "honey", "Purchase local honey at the orchard stall.", "Where do they sell honey from the area", "Is the local honey pasteurized"),
        new("eval", "apple", "Weigh freshly picked apples at the orchard exit.", "Where do I check the weight of my apple harvest", "Which apple varieties grow in the orchard"),
        new("eval", "bread", "Join bread baking classes through the kitchen bulletin board.", "How do I sign up to learn to bake loaves", "Are bread baking classes gluten free"),
        new("eval", "oven", "Reserve the community oven with the kitchen manager.", "Who books the shared oven for me", "Is the community oven gas or electric")
    ];

    public static Notice[] Documents() => (from row in Rows from site in Sites
        select new Notice($"{row.Key}-{site}", $"{site} center. {row.Notice}")).ToArray();

    public static Probe[] Queries(string split) => Rows.Where(r => r.Split == split).SelectMany((r, i) =>
    {
        string Site(int j) => Sites[(i + j * 3) % Sites.Length];
        return Enumerable.Range(0, 4).Select(j => new Probe($"{r.Key}-{j}", $"{r.Key}-{Site(j)}", $"{r.Question} at {Site(j)}?"))
            .Append(new Probe($"{r.Key}-hard", null, $"{r.Unsupported} at {Site(4)}?"))
            .Append(new Probe($"{r.Key}-amb", null, $"{r.Question}?"));
    }).ToArray();
}
