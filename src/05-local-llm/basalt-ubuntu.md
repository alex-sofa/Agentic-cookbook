# Setting up Basalt on Ubuntu

**Problem:** Basalt needs the CUDA toolkit, CMake and a model file before it runs.

**Solution:** Install the CUDA toolkit from NVIDIA's apt repository, build Basalt with CMake, install the Python requirements and download a model.

## Steps

1. Install the CUDA toolkit (Ubuntu 26.04, x86_64):
   ```bash
   wget https://developer.download.nvidia.com/compute/cuda/repos/ubuntu2604/x86_64/cuda-keyring_1.1-1_all.deb
   sudo dpkg -i cuda-keyring_1.1-1_all.deb
   sudo apt-get update
   sudo apt-get -y install cuda-toolkit-13-5
   ```

2. Install CMake:
   ```bash
   sudo apt install cmake
   ```

3. Clone and build:
   ```bash
   git clone https://github.com/jesdga95/basalt && cd basalt
   cmake -S . -B build -DCMAKE_BUILD_TYPE=Release -DBASALT_MODELS=all
   cmake --build build -j
   ```
   The build produces `bin/basalt`, `bin/basalt-bench`, `bin/basalt-probe` and `bin/basalt-vision`.

4. Create a virtual environment, install the Python requirements and the Hugging Face CLI, then download a model:
   ```bash
   python3 -m venv .venv
   source .venv/bin/activate
   pip install --upgrade pip
   pip install -r requirements.txt
   pip install "huggingface_hub[cli]"
   hf download jesdga/Qwen3.8-Flash-Next-Basalt Qwen3.8-FN-NVFP4-DQ6_K.basalt --local-dir models
   ```

Another model, downloaded as a whole repository (custom model example):
```bash
hf download Shockem/Qwen3.8-Flash-Next-GSQ-RCO-abliterated-IQ3_S-Q8PLE-Basalt --local-dir models
```
Without a file name, `hf download` fetches every file in the repository.

## Notes

- The custom model is from a third party. "Abliterated" models have their refusal behavior removed, so apply the same permission limits as for any untrusted model when an agent uses it.

- `-DBASALT_MODELS` is required. Use `all`, or the ids of the models you want, for example `-DBASALT_MODELS=qwen4exp` ([building only some models](https://github.com/jesdga95/basalt/blob/main/docs/building.md#building-only-some-models)).
- On Windows, add `-G Ninja` to the first `cmake` line and run it from an x64 VS 2022 prompt ([platforms](https://github.com/jesdga95/basalt/blob/main/docs/platforms.md#building-on-windows)).
- The `wget` URL contains the Ubuntu version (`ubuntu2604`). Use the matching folder for other releases.
- Run `source .venv/bin/activate` in every new shell before using `hf` or the Python tools.
- Not tested here; the commands come from the Basalt README and your notes.

## References

- [Basalt](https://github.com/jesdga95/basalt)
- [NVIDIA CUDA downloads](https://developer.nvidia.com/cuda-downloads)
