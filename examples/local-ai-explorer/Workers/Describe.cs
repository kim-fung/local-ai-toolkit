using System;
using System.Text.Json;

static partial class Caption
{
    static int Main() => Run(generate => {
        var rgb = JsonSerializer.Deserialize<byte[]>(Console.ReadLine());
        Require(rgb.Length==3*224*224,"image size");
        var image = Image(true);
        for (int y=0; y<224; y++)
        for (int x=0; x<224; x++)
        for (int c=0; c<3; c++) image[0,c,y,x] = rgb[3*(y*224+x)+c]/127.5f-1;
        Console.WriteLine(JsonSerializer.Serialize(generate(image)));
        return 0;
    }, () => {});
}
