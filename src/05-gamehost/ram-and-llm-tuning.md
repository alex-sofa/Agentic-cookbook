# RAM and LLM Tuning on AM5 (gamehost)

This chapter covers running four mixed DDR5 sticks on an AM5 board, how to measure memory bandwidth on Linux, and how RAM bandwidth and quantization affect local LLM speed on an RTX 5070 Ti.

## Contents

- [System](#system)
- [Four DDR5 sticks on AM5](#four-ddr5-sticks-on-am5)
- [BIOS settings and voltages](#bios-settings-and-voltages)
- [Clearing CMOS](#clearing-cmos)
- [Measuring bandwidth on Linux](#measuring-bandwidth-on-linux)
- [Results](#results)
- [LLM impact](#llm-impact)
- [Alternatives for more bandwidth](#alternatives-for-more-bandwidth)
- [References](#references)

## System

The findings apply to this machine; other AM5 boards behave similarly.

| Part | Value |
|---|---|
| Board | ASUS B650 (WIFI II) |
| CPU | Ryzen 9 7900X (2 CCDs) |
| GPU | RTX 5070 Ti, 16 GB GDDR7 (Blackwell, sm_120) |
| RAM kit 1 | 2× Kingston FURY Beast KF556C40BB-32 (from KF556C40BBK4-128), 32 GB, 2Rx8, 1.25 V |
| RAM kit 2 | 2× Kingston FURY Beast KF556C40BB-16, 16 GB, 1Rx8, 1.25 V |
| OS | Linux, headless |

## Four DDR5 sticks on AM5

Four sticks work, but only at reduced speed and only after manual tuning.

- Two sticks per channel (2DPC) load the memory controller. AMD's official speed for 2DPC is around 3600 MT/s.
- Mixing 1R/16 GB and 2R/32 GB sticks makes training harder. The board beeps (memory error) and never posts with default settings, even at 3200 MT/s and 1.2 V.
- First boot after a change retrains memory and takes 5–15 minutes with a black screen. Do not interrupt it.
- Slot letters are channels: A1/A2 = channel A, B1/B2 = channel B. With two sticks, use A2/B2.
- Check the actual layout with:

```bash
sudo dmidecode -t memory | grep -E "Size|Locator|Rank"
```

### Layout options

| Layout | Channels | Max speed reached | Notes |
|---|---|---|---|
| 16+32 per channel | symmetric, 48 GB each | < 4200 | full interleave across 96 GB |
| 16+16 on A, 32+32 on B | asymmetric, 32/64 GB | 4200 CL36 | trains best; top 32 GB only on channel B |
| 2× 32 GB in A2/B2 | 1 stick per channel | 5600 EXPO | fastest, 64 GB |

4400 MT/s failed in all four-stick layouts.

## BIOS settings and voltages

Raise memory-controller voltages before DRAM voltages; change one value at a time.

| Setting | Value used | Safe range | Notes |
|---|---|---|---|
| EXPO / XMP | off (4 sticks) | – | on for 2 sticks |
| DRAM VDD | 1.25 V | 1.25–1.35 V | kit spec 1.25 V, JEDEC default 1.10 V |
| DRAM VDDQ | 1.25 V | 1.25–1.35 V | keep ≥ VDDIO |
| CPU VDDIO/MC | 1.25 V | 1.10–1.30 V | CPU side of the data bus, not in XMP |
| VDD SOC | 1.20–1.25 V | max 1.30 V | AMD hard limit |
| Memory Context Restore | off for training | – | enable once stable |
| Power Down Enable | off | – | |

Next steps toward 4400 (not achieved): timings 40-40-40, VDDIO 1.30 V, SOC 1.25 V, then VDD/VDDQ 1.30–1.35 V. The gain over 4200 is about 5 %.

Save every working state under *Tool → ASUS User Profile*.

## Clearing CMOS

The board has a 2-pin CLRTC header instead of a button.

1. Power off, switch off the PSU, unplug, press the power button once.
2. Short the CLRTC pins for 5–10 s (screwdriver or jumper).
3. If that fails, remove the CR2032 battery for 5–10 minutes.
4. Boot, wait for memory training, press F1, load defaults (F5), save (F10).

## Measuring bandwidth on Linux

Use STREAM with all threads; single-threaded tools and small buffers measure cache, not RAM.

```bash
wget https://www.cs.virginia.edu/stream/FTP/Code/stream.c
gcc -O3 -march=native -fopenmp -mcmodel=medium \
  -DSTREAM_ARRAY_SIZE=200000000 -DNTIMES=20 stream.c -o stream
OMP_NUM_THREADS=24 OMP_PROC_BIND=spread ./stream
```

Pitfalls:

- Arrays above 2 GB need `-mcmodel=medium` (or `large`), otherwise linking fails with `relocation truncated to fit`.
- `sysbench memory` with 1 MB blocks reports ~960 GB/s: that is cache. Use `--memory-block-size=256M --memory-scope=local` if at all.
- MemTest86 bandwidth is single-threaded and capped by one CCD (~60 GB/s).
- STREAM Scale/Add/Triad do not count write-allocate traffic. Real traffic ≈ Triad × 4/3. Copy uses non-temporal stores and is closer to real traffic.
- Linux places pages anywhere in physical memory, so a small array does not isolate the interleaved region of an asymmetric layout.

## Results

Two sticks at 5600 deliver about 20 % more bandwidth than four sticks at 4200; the Infinity Fabric limits the rest.

| Setup | Copy | Triad | Real (≈ Triad × 4/3) |
|---|---|---|---|
| 4 sticks, 96 GB @ 4200 CL36 (asymmetric) | 51.1 GB/s | 37.0 GB/s | ~49 GB/s |
| 2 sticks, 64 GB @ 5600 EXPO | 63.9 GB/s | 43.6 GB/s | ~58 GB/s |

Theoretical peak: 67.2 GB/s at 4200, 89.6 GB/s at 5600. RAM speed +33 % yields bandwidth +18–25 %, because Zen 4 CCDs write at half their read rate over the Infinity Fabric.

## LLM impact

Token generation depends on the share of the model in system RAM; with most weights in VRAM, RAM speed barely matters.

| Format | RAM setup | Generation | Prefill |
|---|---|---|---|
| NVFP4 | 96 GB @ 4200 | ~80 tok/s | ~1k tok/s (likely cold run) |
| NVFP4 | 64 GB @ 5600 | 70–80 tok/s | ~1.5k tok/s |
| Q3 | – | ~110 tok/s | ~3k tok/s |

Findings:

- The faster RAM gave no measurable generation gain for this model; only a small part sits in system RAM.
- The RTX 5070 Ti has native FP4 tensor cores. With 64 GB, NVFP4 prefill (~1.5k tok/s) is about half of Q3 (~3k tok/s); the NVFP4 model does not fit in memory, see the benchmark below.
- NVFP4 (~4.5 bit/weight) generates slower than Q3 (~3.5 bit/weight): more bytes per token and more offload to RAM with 16 GB VRAM.
- NVFP4 quality is close to 8-bit; Q3 loses noticeably on code and long reasoning. For interactive use, NVFP4 is the better choice.
- Measure prefill on the second run of the same prompt; the first run includes warm-up.

### Benchmark: `basalt-bench`, 64 GB @ 5600

Two models on the 2-stick setup (64 GB @ 5600 EXPO), build `fcb2e1aeba`, power limit 300 W, run 1:

```bash
bin/basalt-bench --model models/Qwen3.8-FN-NVFP4-DQ6_K.basalt
bin/basalt-bench --model models/Qwen3.8-FN-GSQ-RCO-abliterated-IQ3_S-Q8PLE.basalt
```

| Test | NVFP4-DQ6_K | IQ3_S-Q8PLE |
|---|---|---|
| Weights loaded | 62.5 GiB in 26 s | 51.5 GiB in 22 s |
| pp16384 prefill (16,676 tokens) | 1166 tok/s | 3919 tok/s |
| tg conv | 84 tok/s (74.4 % accept, draft 2.31) | 123 tok/s (72.0 %, 2.09) |
| tg struct | 129 tok/s (98.6 %, 6.91) | 202 tok/s (96.4 %, 6.55) |
| tg prose | 79 tok/s (69.7 %, 1.76) | 122 tok/s (66.7 %, 1.75) |

- The NVFP4 model is 67.8 GiB against 65.9 GiB free VRAM + RAM. The engine reads 2283 experts (5.9 GiB) from the SSD while generating and keeps the hottest 49.45 GiB in RAM, with a 6 GiB safety headroom. The IQ3_S model printed no such warning.
- The SSD reads are the likely reason for the gap: prefill is 3.4× and generation 1.5–1.6× faster with the smaller model, even though both prompts are the same length.
- Generation speed follows the accept rate: 202 tok/s at 96.4 % (structured output) against 122 tok/s at 66.7 % (prose).
- With 64 GB, a model that fits in memory beats the better quality of NVFP4. A smaller quant or more free RAM removes the SSD reads.

Getting more of the model into VRAM:

- Quantize the KV cache to 8 bit or shorten the context.
- For MoE models, offload only expert weights (llama.cpp: `--n-cpu-moe N` or `-ot "exps=CPU"`).
- Leave 0.5–1 GB VRAM free; check with `nvidia-smi`.
- Check the engine log for the FP4 kernel path; "Marlin", "fallback" or "dequant" on sm_120 means no native FP4.

Decision rule:

- Model and context fit in ~55–60 GB → 2× 32 GB @ 5600.
- More than 64 GB needed → 4 sticks @ 4200 (−18 % bandwidth, +50 % capacity).

## Alternatives for more bandwidth

More bandwidth needs more memory channels, not faster desktop RAM.

| Platform | Channels | All-core bandwidth |
|---|---|---|
| Desktop DDR4-3200–3600 (4× 32 GB) | 2 | ~45–50 GB/s |
| This system, 4 sticks @ 4200 | 2 | ~49 GB/s |
| This system, 2 sticks @ 5600 | 2 | ~58 GB/s |
| Threadripper 3000 | 4 DDR4 | ~85–95 GB/s |
| EPYC 7002/7003, 8 DIMMs | 8 DDR4 | ~100–170 GB/s |

EPYC notes:

- Use CPUs with many CCDs (Milan 7513/7543/7713, Rome 7532/7542). 2-CCD parts (7252–7282, 7313) cannot use 8 channels; 4-CCD parts (7302, 7402, 7502) reach roughly 100–120 GB/s.
- Fill all 8 channels with identical DDR4-3200 RDIMMs.
- Boards: Supermicro H12SSL-i, ASRock Rack ROMED8-2T, Gigabyte MZ31-AR0 (check revision for Rome/Milan).
- Idle power 80–120 W, server cooler (SP3), long boot.
- RDIMM prices dominate the cost (Dec 2026: ~1,500 € for 8× 16 GB from dealers). Complete used packages with RAM are the cheaper route.

Mining-rig boards (Celeron, one DIMM, PCIe x1) are unsuitable for RAM offload; they only pool VRAM across many GPUs.

## References

- Kingston KF556C40BB-64 datasheet: <https://www.kingston.com/datasheets/KF556C40BB-64.pdf>
- ASUS, How to clear CMOS: <https://www.asus.com/support/faq/1040820/>
- STREAM benchmark: <https://www.cs.virginia.edu/stream/>
