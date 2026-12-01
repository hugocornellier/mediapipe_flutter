# Interactive Segmenter CPU masks change between nightly 20261124 and 20261125

A minimal reproduction against Google's prebuilt MediaPipe Tasks C libraries
(`gs://mediapipe-assets/prebuilts/mediapipe_tasks_c/`). It needs no Flutter or Dart,
only a C compiler, curl and python3.

## Summary

From nightly 20261125 (CL 1029833086, carried into 1.3.0 / CL 1032976888),
Interactive Segmenter on CPU returns different confidence masks for the same
model, image and strokes. On a blank image, 1,797 of 44,850 pixels change
side of 0.5, and the largest difference is 0.72. 20261124 (CL 1028958719) and
1.2.3 (CL 1019408370) still match the 1.2.3 Python wheel's masks bit for bit.

**Cause, narrowed:** the model file, the stroke rasterization, the image
preprocessing and the output post-processing are all unchanged. The change is
in which CPU kernels run the model. The model is `interactive_segmentation.task`,
which is hybrid quantized: int8 per-channel weights and float32 activations.

- Through 20261124, its encoder outputs match public LiteRT's builtin
  (non-delegated) CPU kernels bit for bit.
- From 20261125, they match public LiteRT's XNNPACK delegate bit for bit.

So the CPU inference path for this graph moved from TFLite builtin kernels to
XNNPACK between CL 1028958719 and CL 1029833086. One possible cause is that
XNNPACK became the default delegate, or that it began taking dynamic-range
(int8-weight) conv layers. The new results differ slightly on every CPU (as
XNNPACK output does), so masks no longer match across machines either.

## Run it

```sh
sh run.sh 1.2.3 20261124 20261125 1.3.0          # macOS arm64, Linux x86_64, Linux arm64
pip install ai-edge-litert==2.4.1 numpy           # only for the fingerprint step
sh tools/fingerprint.sh 1.2.3 20261124 20261125 1.3.0
```

`run.sh` does the following:

1. Downloads the official model from Hugging Face and checks it is sha256
   `38431bc66b883404e8397f74c3579404315b9b52b04a46c6346fe906a7309b03`.
   Set `MODEL=path` to use a local copy.
2. For each version, downloads the vision library, 5 headers and `BUILD_INFO`.
3. Builds `iseg_repro.c` against them and runs 4 cases on `MP_DELEGATE_CPU`.

Each case prints a line like this:

```
ISEG blank  n=44850 bit_identical=7465 max=0.716032 mean=0.0378465 over0.01=17296 flips@0.5=1797 ...  [DIFFERS]
```

The comparison is against `reference/*.f32.gz`: the masks from Google's
`mediapipe` 1.2.3 Python wheel, CPU, macOS arm64. Masks are written as raw
float32 to `work/out/VERSION/PLATFORM/`. Use `iseg_repro --compare A.f32 B.f32`
to compare any two.

The cases are the exact stroke histories of the repo's Interactive Segmenter
tests:

| case | image | stroke |
|---|---|---|
| blank | 299x150 all-zero RGB | POSITIVE (0.66, 0.55) |
| raw-dog | `inputs/animals-299x150.rgb` | POSITIVE (0.66, 0.55) |
| raw-lasso-unfinished | same | LASSO (0.52,0.2) (0.78,0.2) (0.78,0.98) (0.52,0.98), `completed=false` |
| file-cat | `inputs/cats_and_dogs.jpg` (MpImageCreateFromFile) | POSITIVE (0.27, 0.8) |

About the inputs:

- `cats_and_dogs.jpg` is Google's unchanged sample image from
  `https://storage.googleapis.com/mediapipe-assets/cats_and_dogs.jpg`.
- `animals-299x150.rgb` is that image's decode sampled at every 4th row and
  column and cropped to 299 columns.

Both come from the flutter-mediapipe repo test fixtures.

## Expected vs actual

Each version is compared with 1.2.3 on the same machine. The figures are max
|d| and flips@0.5.

| machine | 20261124 | 20261125 = 1.3.0, blank | raw-dog | lasso | file-cat |
|---|---|---|---|---|---|
| Mac M4 Max (local) | bit-identical | 0.716 / 1797 | 0.091 / 2 | 0.311 / 326 | 0.038 / 6 |
| macos-15 runner (M1) | bit-identical | 0.716 / 1797 | 0.029 / 2 | 0.308 / 198 | 0.040 / 9 |
| ubuntu-24.04-arm | bit-identical | 0.716 / 1797 | 0.059 / 2 | 0.313 / 234 | 0.059 / 7 |
| ubuntu-24.04 (x86_64) | bit-identical | 0.732 / 1121 | 0.055 / 1 | 0.310 / 129 | 0.045 / 7 |

Notes:

- 20261125 and 1.3.0 give identical output on each machine.
- On all arm64 machines, 1.2.3 and 20261124 equal the Python wheel's
  references bit for bit.
- On x86_64, 1.2.3 differs from the arm64 references (blank max 0.606,
  578 flips). That is expected, because builtin hybrid kernels differ per ISA.
- After the change, no two of the four machines give the same masks.

CI runs (GitHub-hosted runners, this exact package):
- harness: https://github.com/hugocornellier/mediapipe_flutter/actions/runs/46586444143
- harness + fingerprint: https://github.com/hugocornellier/mediapipe_flutter/actions/runs/46588537375
  (workflow: `.github/workflows/isrepro.yml` on branch `ci/isrepro-linux`)

## Library builds

| version | piper_changelist | darwin_arm64 sha256 | linux_x86_64 sha256 | linux_arm64 sha256 |
|---|---|---|---|---|
| 1.2.3 | 1019408370 | `c4e8aa50a98a9b5d4a3f7883bf0bad2c1ca8bea66474ef3e14232fe8ee716c21` | `e86556f45ee840bc0041bb1948059288dde36ef87a41b8f474735ea011c6c216` | `4505468c775bc2893d8771c9a390d4f5df083c441ea1f8395723af90a4eb6867` |
| 20261124 | 1028958719 | `d7d8bdd821488c6565da50f3e07057bee6196fb0cb9c090012b333ee68d1a464` | `7fbaff68184fffadfb9a4f2c592513805df08db1c197363e6f37b8899e2cdea1` | `846c27c368e84a16a069cc465e5b0cf84adf184faba414892f78c5021897fb2f` |
| 20261125 | 1029833086 | `a177010275fbae6972f3aafedd837ae6b73f7bd8d7540ad64fcc51a0eee35e6d` | `c3ce57351c62b492ee37bfa690c3108248d66a85f43a786eeac338825cd3d8bc` | `19ea094ea8400ea36af50e611e9422872b10fa83e718710e56bbc26bd5d6e340` |
| 1.3.0 | 1032976888 | `79efd3716bd1cf7d9c87cf2f16905d6aef522abab4adc02db4a77c70aa59dca0` | `967560c506a28acd20446f19037ffed9609159108b83f9a1c53d32812ce05a7e` | `4bcf4ce1f1385e0cd2908b2bed8b805c57166908a9b13e3228fb656cf6bee893` |

## How it was narrowed (macOS M4, all four libraries)

1. **Model:** it is the same external file for every version; its sha256 is
   checked above.
2. **Embedded graph config:** the FileDescriptorProtos and calculator strings
   in the 20261124 and 20261125 dylibs are identical. The string diff shows
   only reduce.cc, ml_drift GPU, litert_lm and absl changes.
3. **Inputs to the model:** we swapped the bundle's decoder for a probe that
   copies one of its inputs to the output.
   - The stroke heatmap (`input_21`) is bit-identical across all four
     versions on all cases.
   - The image tensor is bit-identical on the blank image.
   - With a nearest-neighbour probe, all 3 channels of the image tensor are
     bit-identical on every case and every version. A bilinear probe differs
     only at about 1 ULP, which is that probe's own resize op.

   So preprocessing, stroke rasterization and mask post-processing are
   unchanged.
4. **Float weights:** we dequantized both tflite models' int8 weights to
   float32, which gives the same graph. 20261124 and 20261125 then agree to
   4.4e-5 with 0 flips.
5. **Encoder outputs:** a probe decoder exposes encoder feature maps. All five
   already differ between 20261124 and 20261125:

   | encoder output | blank max abs |
   |---|---|
   | 384x384x16 | 0.006 |
   | 192x192x24 | 0.034 |
   | 96x96x40 | 0.18 |
   | 48x48x80 | 0.30 |
   | 24x24x192 | 0.20 |

   The difference grows with depth, like accumulated rounding in the int8
   conv layers.
6. **Kernel fingerprint** (`tools/fingerprint.sh`): run the encoder on the
   zero image with public LiteRT in three modes. Then compare the exact float
   values in MediaPipe's feature map 0 with each mode's output:

   ```
   FINGERPRINT 1.2.3     most_common=-3.1697912 (x43660) litert-xnnpack=0/7 litert-builtin=5/7 litert-reference=4/7
   FINGERPRINT 20261124  most_common=-3.1697912 (x43660) litert-xnnpack=0/7 litert-builtin=5/7 litert-reference=4/7
   FINGERPRINT 20261125  most_common=-3.1646650 (x36841) litert-xnnpack=5/9 litert-builtin=0/9 litert-reference=0/9
   FINGERPRINT 1.3.0     most_common=-3.1646650 (x36841) litert-xnnpack=5/9 litert-builtin=0/9 litert-reference=0/9
   ```

   - Through 20261124, the dominant value -3.1697912 is exactly LiteRT's
     builtin-kernel value.
   - From 20261125, it is -3.1646650, exactly LiteRT's XNNPACK value.

   The values that match no mode come from the mask's final resize, which
   blends neighbours along edges.

   CI gives the same split with the stable `ai-edge-litert==2.4.1`:

   | runner | 1.2.3 and 20261124 | 20261125 and 1.3.0 |
   |---|---|---|
   | ubuntu-24.04 (x86_64) | builtin 5/9, reference 5/9, xnnpack 0/9 | xnnpack 5/7, builtin 0/7, reference 0/7 |
   | ubuntu-24.04-arm | builtin 5/7, reference 4/7, xnnpack 0/7 | xnnpack 5/7, builtin 0/7, reference 0/7 |
   | macos-15 (M1) | builtin 5/7, reference 4/7, xnnpack 0/7 | xnnpack 5/7, builtin 0/7, reference 0/7 |

   The dominant XNNPACK value itself differs by machine (-3.1646650 on the
   M4, -3.1646652 on the M1 and both Linux runners), because XNNPACK picks its
   microkernels by CPU.
7. **Public LiteRT:** nightlies 2.5.0.dev20261123 to dev20261126, which
   include LiteRT 9c671b54a (reduce.cc), give bit-identical encoder and
   decoder outputs in every mode. So a public kernel change between those
   days does not explain it. The difference is which kernels MediaPipe
   selects.

`tools/dec_feat0.tflite` is the probe decoder: the official decoder graph
replaced by a 1x1 identity conv on `input_22` channel 0, then
RESIZE_NEAREST_NEIGHBOR to 768x768. Unused weight buffers are emptied.
`tools/fingerprint.py make` swaps it into a copy of the official bundle, and
the encoder is left untouched.

## Question for the MediaPipe team

Did CL range 1028958719..1029833086 change the CPU delegate or XNNPACK
settings for Tasks vision graphs? Examples would be XNNPACK on by default
in InferenceCalculatorCpu, or XNNPACK dynamic-range / int8-weight conv
support. If so, is the change in Interactive Segmenter masks intended?
If it is, the Python and other 1.3.0 packages will change their references
the same way.
