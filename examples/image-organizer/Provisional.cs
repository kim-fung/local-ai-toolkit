using System;
using System.IO;
using System.Linq;
using Microsoft.ML.OnnxRuntime.Tensors;

// Separate executable: the synthetic demo never compiles this entry point.
static partial class Caption
{
    static int Main(string[] args)
    {
        if (args.Length != 2 || args[0] != "allow-user-image") return 2;
        void CheckCancel()
        {
            if (File.Exists(args[1])) throw new OperationCanceledException("Cancelled.");
        }
        return Run(generate => {
            string root = AppContext.BaseDirectory;
            byte[] rgb = File.ReadAllBytes(Path.Combine(root,"selected.rgb"));
            Require(rgb.Length == Size*Size*3,"Unexpected crop size");
            var image = new DenseTensor<float>(new[] {1,3,Size,Size});
            int i = 0;
            for (int y=0; y<Size; y++)
            for (int x=0; x<Size; x++)
            {
                int pixel = (rgb[i++] << 16) | (rgb[i++] << 8) | rgb[i++];
                for (int c=0; c<3; c++) image[0,c,y,x] = Channel(pixel,c);
            }
            string text = generate(image);
            CheckCancel();
            Require(!string.IsNullOrWhiteSpace(text) && !text.Any(char.IsControl),"Invalid caption");
            using var output = new StreamWriter(File.Open(Path.Combine(root,"proposal.txt"),FileMode.CreateNew));
            output.Write(text);
            return 0;
        }, CheckCancel);
    }
}
