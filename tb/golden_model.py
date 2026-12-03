#!/usr/bin/env python3
"""
Golden Reference Model for `int8_classifier_core`
Course  : Aplikasi Sistem Digital (ACK3DAB3)
Project : Perancangan Portable Core INT8 Classifier Berbasis FSM

This script implements the bit-accurate reference model of the 3x3 INT8
classifier core and exports test vectors for SystemVerilog simulation.

Mathematical Specification (must match `src/int8_classifier_core.sv` 100%):
  1. Input      : 9 signed 8-bit integers (range: -128 .. +127)
  2. Accumulate : sum_val = sum(matrix_3x3) in signed 16-bit precision
  3. ReLU       : relu_val = max(0, sum_val)
  4. Classify   :
       - Class 0 : relu_val < THRESH_1           (default: 0 .. 99)
       - Class 1 : THRESH_1 <= relu_val < THRESH_2 (default: 100 .. 499)
       - Class 2 : relu_val >= THRESH_2          (default: 500 .. 1143)
"""

from __future__ import annotations

import argparse
import os
import random
from dataclasses import dataclass
from typing import List, Sequence, Tuple

# Default RTL parameters (must match src/int8_classifier_core.sv)
NUM_ELEMENTS = 9
INT8_MIN = -128
INT8_MAX = 127
THRESH_1 = 100
THRESH_2 = 500


@dataclass(frozen=True)
class GoldenResult:
    name: str
    elements: Tuple[int, ...]
    acc_sum: int
    relu_val: int
    pred_class: int


def validate_int8_vector(elements: Sequence[int]) -> None:
    """Ensure the input contains exactly 9 valid signed INT8 values."""
    if len(elements) != NUM_ELEMENTS:
        raise ValueError(
            f"Expected {NUM_ELEMENTS} elements (3x3 matrix), got {len(elements)}"
        )
    for idx, val in enumerate(elements):
        if not (INT8_MIN <= val <= INT8_MAX):
            raise ValueError(
                f"Element[{idx}]={val} out of INT8 range [{INT8_MIN}, {INT8_MAX}]"
            )


def classify_int8_3x3(
    elements: Sequence[int],
    thresh_1: int = THRESH_1,
    thresh_2: int = THRESH_2,
) -> Tuple[int, int, int]:
    """
    Bit-accurate reference model of `int8_classifier_core`.

    Returns:
        (acc_sum, relu_val, pred_class)
    """
    validate_int8_vector(elements)

    # 16-bit signed accumulation (max = 1143, min = -1152 -> never overflows 16-bit)
    acc_sum = sum(int(x) for x in elements)

    # ReLU operation
    relu_val = 0 if acc_sum < 0 else acc_sum

    # Threshold-based classification
    if relu_val < thresh_1:
        pred_class = 0
    elif relu_val < thresh_2:
        pred_class = 1
    else:
        pred_class = 2

    return acc_sum, relu_val, pred_class


def int8_to_hex(val: int) -> str:
    """Convert signed INT8 [-128, 127] to 2-digit two's-complement hex."""
    return f"{val & 0xFF:02x}"


def build_directed_cases() -> List[Tuple[str, List[int]]]:
    """Build targeted corner-case and threshold-boundary test cases."""
    return [
        ("all_zeros", [0, 0, 0, 0, 0, 0, 0, 0, 0]),
        ("all_min_int8", [-128] * 9),
        ("all_max_int8", [127] * 9),
        ("negative_relu_clamp", [-10, -20, -30, 5, -1, 0, -4, 2, -15]),
        ("sum_minus_one", [-1, 0, 0, 0, 0, 0, 0, 0, 0]),
        ("thresh1_minus_one_99", [11, 11, 11, 11, 11, 11, 11, 11, 11]),
        ("thresh1_exact_100", [11, 11, 11, 11, 11, 11, 11, 11, 12]),
        ("thresh1_plus_one_101", [11, 11, 11, 11, 11, 11, 11, 11, 13]),
        ("thresh2_minus_one_499", [55, 55, 55, 55, 55, 55, 55, 55, 59]),
        ("thresh2_exact_500", [55, 55, 55, 55, 55, 55, 55, 55, 60]),
        ("thresh2_plus_one_501", [55, 55, 55, 55, 55, 55, 55, 55, 61]),
        ("mixed_cancel_to_zero", [127, -127, 64, -64, 32, -32, 1, -1, 0]),
        ("mixed_pos_class1", [100, -50, 80, -30, 60, -10, 40, -20, 30]),
        ("mixed_pos_class2", [120, 110, 100, 90, 80, -50, 40, 30, -10]),
    ]


def build_random_cases(num_random: int, seed: int = 42) -> List[Tuple[str, List[int]]]:
    """Generate deterministic pseudo-random 3x3 INT8 matrices."""
    rng = random.Random(seed)
    cases: List[Tuple[str, List[int]]] = []
    for i in range(num_random):
        if i % 3 == 0:
            # Bias around moderate positive values to exercise Class 1 & boundaries
            vec = [rng.randint(-40, 90) for _ in range(NUM_ELEMENTS)]
        elif i % 3 == 1:
            # Bias toward larger positive values to exercise Class 2
            vec = [rng.randint(20, 127) for _ in range(NUM_ELEMENTS)]
        else:
            vec = [rng.randint(INT8_MIN, INT8_MAX) for _ in range(NUM_ELEMENTS)]
        cases.append((f"rand_{i:02d}", vec))
    return cases


def generate_vectors(
    num_random: int = 26,
    seed: int = 42,
    hex_out_path: str = "tb/test_vectors.hex",
    summary_out_path: str = "tb/test_vectors_summary.txt",
) -> List[GoldenResult]:
    """Evaluate all test cases and write hex + human-readable vector files."""
    all_cases = build_directed_cases() + build_random_cases(num_random, seed)
    results: List[GoldenResult] = []

    os.makedirs(os.path.dirname(hex_out_path) or ".", exist_ok=True)

    with open(hex_out_path, "w", encoding="utf-8") as f_hex, open(
        summary_out_path, "w", encoding="utf-8"
    ) as f_sum:
        f_sum.write(
            f"# Golden Model Test Vectors (THRESH_1={THRESH_1}, THRESH_2={THRESH_2})\n"
        )
        f_sum.write(
            f"{'ID':<4} {'Name':<24} {'Sum':>6} {'ReLU':>6} {'Class':>5}  Elements (3x3 flattened)\n"
        )
        f_sum.write("-" * 96 + "\n")

        for idx, (name, vec) in enumerate(all_cases):
            acc_sum, relu_val, pred_class = classify_int8_3x3(vec)
            results.append(
                GoldenResult(
                    name=name,
                    elements=tuple(vec),
                    acc_sum=acc_sum,
                    relu_val=relu_val,
                    pred_class=pred_class,
                )
            )
            hex_bytes = " ".join(int8_to_hex(x) for x in vec)
            f_hex.write(f"{hex_bytes} {pred_class:02x}\n")
            f_sum.write(
                f"{idx:<4} {name:<24} {acc_sum:>6} {relu_val:>6} {pred_class:>5}  {vec}\n"
            )

    return results


def main() -> None:
    script_dir = os.path.dirname(os.path.abspath(__file__))
    default_hex = os.path.join(script_dir, "test_vectors.hex")
    default_sum = os.path.join(script_dir, "test_vectors_summary.txt")

    parser = argparse.ArgumentParser(
        description="Golden reference model & test vector generator for int8_classifier_core."
    )
    parser.add_argument(
        "--num-random",
        type=int,
        default=26,
        help="Number of random 3x3 test vectors to append (default: 26)",
    )
    parser.add_argument(
        "--seed",
        type=int,
        default=42,
        help="Random seed for reproducible test vectors (default: 42)",
    )
    parser.add_argument(
        "--out-hex",
        default=default_hex,
        help=f"Output hex vector file path (default: {default_hex})",
    )
    parser.add_argument(
        "--out-summary",
        default=default_sum,
        help=f"Output readable summary file path (default: {default_sum})",
    )
    args = parser.parse_args()

    results = generate_vectors(
        num_random=args.num_random,
        seed=args.seed,
        hex_out_path=args.out_hex,
        summary_out_path=args.out_summary,
    )

    class_counts = {0: 0, 1: 0, 2: 0}
    for r in results:
        class_counts[r.pred_class] += 1

    print(f"[GOLDEN MODEL] Generated {len(results)} test vectors -> {args.out_hex}")
    print(
        f"[GOLDEN MODEL] Class distribution: "
        f"Class 0={class_counts[0]}, Class 1={class_counts[1]}, Class 2={class_counts[2]}"
    )


if __name__ == "__main__":
    main()
