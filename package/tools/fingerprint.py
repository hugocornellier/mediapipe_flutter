"""fingerprint.py: which CPU kernel family produced MediaPipe's encoder output?

  python3 fingerprint.py make MODEL.task dec_feat0.tflite PROBE.task
      Writes PROBE.task: the official bundle with its decoder replaced by a
      probe decoder that outputs encoder feature map 0 (input_22, channel 0)
      through a 1x1 identity conv and a nearest-neighbour resize, so the
      MediaPipe mask carries the encoder's raw float values unchanged.
      The encoder (the int8-weight model under test) is untouched.

  python3 fingerprint.py compare MODEL.task OUT_DIR VERSION [VERSION ...]
      Runs the official encoder on a zero image (what MediaPipe feeds it for
      the blank image; verified bit-identical across versions) with public
      LiteRT (ai-edge-litert) in three resolver modes, and counts how many of
      the flat-region values in OUT_DIR/VERSION/blank.f32 (written by
      iseg_repro with PROBE.task) each mode reproduces exactly.
"""
import sys, zipfile, collections
import numpy as np


def make(task, dec, out):
    with zipfile.ZipFile(task) as z, zipfile.ZipFile(out, 'w', zipfile.ZIP_STORED) as o:
        for i in z.infolist():
            data = open(dec, 'rb').read() if 'decoder' in i.filename else z.read(i)
            o.writestr(zipfile.ZipInfo(i.filename, date_time=(1980, 1, 1, 0, 0, 0)), data)


def compare(task, outdir, versions):
    from ai_edge_litert.interpreter import Interpreter, OpResolverType as R
    with zipfile.ZipFile(task) as z:
        enc = z.read([n for n in z.namelist() if 'encoder' in n][0])
    zero = np.zeros((1, 768, 768, 3), np.float32)
    ref = {}
    for mode, rt in (('litert-xnnpack', R.AUTO),
                     ('litert-builtin', R.BUILTIN_WITHOUT_DEFAULT_DELEGATES),
                     ('litert-reference', R.BUILTIN_REF)):
        it = Interpreter(model_content=enc, experimental_op_resolver_type=rt, num_threads=1)
        it.allocate_tensors()
        it.set_tensor(it.get_input_details()[0]['index'], zero)
        it.invoke()
        o = [d for d in it.get_output_details() if d['shape'][1] == 384][0]
        ref[mode] = set(it.get_tensor(o['index'])[0, :, :, 0].ravel().tolist())
    for v in versions:
        a = np.fromfile('%s/%s/blank.f32' % (outdir, v), np.float32)
        # The mask is resized back to the image size, which blends values at
        # edges; values that occur >= 50 times come from flat regions.
        u, c = np.unique(a, return_counts=True)
        flat = set(u[c >= 50].tolist())
        top = collections.Counter(a.tolist()).most_common(1)[0]
        hits = ' '.join('%s=%d/%d' % (m, len(flat & s), len(flat)) for m, s in ref.items())
        print('FINGERPRINT %-9s most_common=%.7f (x%d) %s' % (v, top[0], top[1], hits))


if __name__ == '__main__':
    if sys.argv[1] == 'make':
        make(*sys.argv[2:5])
    else:
        compare(sys.argv[2], sys.argv[3], sys.argv[4:])
