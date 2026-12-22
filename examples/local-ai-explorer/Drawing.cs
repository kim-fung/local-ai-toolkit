using System;

// Same synthetic RGB buffer for the preview, classifier and caption encoder.
static class Drawing
{
    public static byte[] Pixels(bool clock)
    {
        var rgb = new byte[224*224*3];
        int i = 0;
        for (int y=-112; y<112; y++)
        for (int x=-112; x<112; x++)
        {
            int color = clock ? Dial(x,y) : Sign(x,y+18);
            rgb[i++] = (byte)(color>>16);
            rgb[i++] = (byte)(color>>8);
            rgb[i++] = (byte)color;
        }
        return rgb;
    }

    static int Dial(int x, int y)
    {
        double r = Math.Sqrt(x*x+y*y);
        if (r>98) return 0xd7cbb7;
        bool tick = r>73 && Math.Cos(Math.Atan2(y,x)*12)>.96;
        bool hand = (Math.Abs(x)<3 && y<0 && y>-65) || (Math.Abs(y)<4 && x>0 && x<48);
        return r>87 || r<7 || hand || tick ? 0x141414 : 0xfafafa;
    }

    static int Sign(int x, int y)
    {
        int edge = Math.Max(Math.Max(Math.Abs(x),Math.Abs(y)),(int)((Math.Abs(x)+Math.Abs(y))/Math.Sqrt(2)));
        if (edge>83) return y>0 && Math.Abs(x)<7 ? 0x707070 : 0x73b6ee;
        string[] text = {"1111011110111101110","1000000100100101001","1111000100100101110","0001000100100101000","1111000100111101000"};
        bool letter = x>=-57 && x<57 && y>=-20 && y<20 && text[(y+20)/8][(x+57)/6]=='1';
        return letter || (edge>75 && edge<82) ? 0xffffff : 0xd71116;
    }
}
