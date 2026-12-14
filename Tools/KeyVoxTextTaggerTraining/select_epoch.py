"""Continue synthetic-only updates while macro dev average precision increases."""
import argparse
import json
from pathlib import Path
import shutil
import subprocess
import sys

import numpy as np

from examples import RUN, manifest


def invoke(script, *args):
    subprocess.run([sys.executable, "-B", "-u", Path(__file__).with_name(script+".py"), *args], check=True)


def select(stage):
    def metric(prefix):
        return json.loads((RUN/(prefix+".curve.json")).read_text())["macro_ap"]

    if not (RUN/(stage+".curve.json")).exists():
        invoke("curves", stage)
    best = metric(stage)
    with np.load(RUN/(stage+".checkpoint.npz")) as state:
        if state["next"].item() != len(manifest()):
            raise ValueError("Finish the current pass before selection")
        epoch = int(state["epoch"])
    while True:
        prefix = f"{stage}-{epoch+1}"
        invoke("fit", stage, "--epoch", str(epoch+1))
        invoke("curves", stage, "--epoch", str(epoch+1))
        score = metric(prefix)
        print(stage, epoch+1, "macro AP", score, "best", best, flush=True)
        if score <= best:
            break
        for suffix in (".npz", ".checkpoint.npz", ".curve.json", ".predictions.json"):
            current = RUN/(stage+suffix)
            if epoch == 1:
                shutil.copyfile(current, RUN/(stage+"-1"+suffix))
            shutil.copyfile(RUN/(prefix+suffix), current)
        epoch += 1
        best = score
    print("Selected", stage, epoch, best)


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("stage", choices=["teacher", "student"])
    select(parser.parse_args().stage)
