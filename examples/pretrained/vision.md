# MobileNetV2 image classification

`Vision.Run(session, labels)` classifies three deterministic drawings: an analog wall clock, a tennis ball and curved zebra stripes. It creates all pixels in memory. The caller supplies and owns the session and supplies the labels. The example reads no pictures, opens no camera and makes no network requests.

Use [onnxmodelzoo/mobilenetv2-12 at revision `23a2a25eaaa6fcd61865414c8a1acf13dda66b7a`](https://huggingface.co/onnxmodelzoo/mobilenetv2-12/tree/23a2a25eaaa6fcd61865414c8a1acf13dda66b7a) and the ONNX Models [ImageNet synset.txt](https://github.com/onnx/models/blob/c5cae0f1942c8d7727372c7b1f6b485aa39e4421/validated/vision/classification/synset.txt). Keep all 1,000 lines in file order. Output index 0 maps to the first line; there is no background offset. Shape checks alone cannot verify model identity or label order.

## Input and output

Before running, the two positive probes were assigned zero-based ImageNet targets 409 or 892 (analog clock or wall clock) and 852 (tennis ball), using the [pinned label file](https://github.com/onnx/models/blob/c5cae0f1942c8d7727372c7b1f6b485aa39e4421/validated/vision/classification/synset.txt). Report both top-one and top-five hits, including misses. The stripes are a texture-only negative: a forced class ranking never establishes an animal's presence.

- `Vision.Prepare(rgb)` takes exactly 150,528 bytes: 224 rows from top to bottom, 224 pixels per row from left to right, three bytes per pixel in RGB order, without padding or alpha. The caller handles any decoding, cropping and resizing.
- Following the [MobileNet README](https://github.com/onnx/models/tree/main/validated/vision/classification/mobilenet), each channel becomes `(byte / 255.0 - mean) / std`. RGB means are `(0.485, 0.456, 0.406)` and standard deviations are `(0.229, 0.224, 0.225)`. The float32 tensor is `[1,3,224,224]`: one contiguous plane each for red, green and blue.
- `Vision.Scores(session, rgb)` includes preparation and returns a managed copy of the 1,000 finite raw logits in class order. The session must have one float32 input and one float32 `[1,1000]` output. A dynamic batch dimension is accepted; each call processes one image.
- `Run` prints the five largest logits per drawing, resolving ties by lower index. Softmax uses all 1,000 logits, subtracting the largest before exponentiation for numerical stability. The five percentages generally sum to less than 100%.

**Interpretation:** These drawings differ from the natural photographs used for ImageNet classification. Stripes alone give no evidence of an actual animal. Even a large percentage can accompany a wrong prediction. The first run reported both positive probes without gating success on their rank. The regression check now requires both positives in the top five; it leaves the texture control unscored. It cannot establish general accuracy or calibrated confidence.

`Vision.SelfTest()` runs without a native session. It checks known RGB values and plane offsets, short and oversized buffers, nonfinite logits, ranking, tie handling and softmax with large logits. It cannot verify the model file, label provenance or execution provider.
