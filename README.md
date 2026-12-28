# Strata Converter for macOS

[Project page](https://foofly.github.io/strata-converter/) · [Releases](https://github.com/foofly/strata-converter/releases) · [Builds](https://github.com/foofly/strata-converter/actions)

A SwiftUI interface for preparing Qwen4 35B-A3B MoE text packs on Apple silicon. Paste a Hugging Face repository URL, choose a Safetensors folder or select the first local GGUF shard. Follow progress in the app and reuse completed stages after stopping.

## Install

1. Use an Apple silicon Mac with macOS 14 or later, Git and Python 3.14. With Homebrew, run `brew install python@3.14 git`.
2. Download **Strata-Converter-arm64.zip** from Releases. Extract it to a writable location and keep the folder together.
3. Run **Setup.command** once with internet access. It downloads and checksum-verifies the Qwen4 Metal engine, fetches pinned Strata and llama.cpp revisions and installs Python packages including PyTorch in a local virtual environment.
4. Open **Strata Converter.app**. The app is ad hoc signed and has no Apple notarization. macOS may require approval in Privacy & Security. Verify the release checksum before opening.

## Convert

Select **Check source** before **Convert for Strata**. The [example repository](https://huggingface.co/OpenUncensored/Qwen4-35B-A3B-Uncensored) has about 114 GB of weights. Budget at least 352 GB plus temporary space for Q4_K_M. Q8_0 needs more space. Existing GGUFs retain their quantization. Keep all input shards together.

Use a dedicated working folder outside the input directory. Retry with the same settings to reuse completed stages. Start in a fresh folder after changing local files. Keep the pack, trunk GGUF and PLE source together. Paths.txt lists the outputs.

Experimental text conversion only. Vision and MTP are excluded. The example converted successfully at Q4_K_M. A short chat prompt succeeded on a Mac with 24 GB unified memory. Strata may reject custom layouts or quantizations.

## Metal expert cache

The app detects unified memory. On 24 GB Macs it recommends **7 GB** for the expert cache. Other Macs default to **Auto**, which lets Strata choose. The picker allows up to half the installed memory, capped at 16 GB. Reduce the setting if memory pressure rises. New launchers use direct PLE reads.

On one 24 GB M4 running the example Q4_K_M pack, a user saw **7.7 tok/s** before tuning and **21.2 tok/s** over 251 output tokens with the 7 GB cache. A separate 64-token test on that Mac measured 6.9 tok/s initially, 15.8 tok/s tuned and 20.5 tok/s on repeat. Prompt, context, cache warmth and other apps affect speed.

## Chat on your Mac

Click **Load model…** in the converter, select the finished quantization folder (Q4_K_M, Q8_0 or native) and confirm the launch. This writes Load in Strata.command and strata-gui.json using the selected cache. Existing v0.1.2 packs work without reconversion. The original Chat with Qwen4.command retains the settings used at conversion. If the server is already running, click **Open chat**. This starts Strata’s Qwen4 Metal engine with a 4096-token context and opens http://127.0.0.1:8794/ in your browser. Keep Terminal open. Press Control-C there to stop before switching models. The server listens only on this Mac. The launcher uses absolute paths, so keep both the converter and model in place.

### Use the Strata desktop app

1. Start the model as above and wait for the local server to become ready.
2. In Strata desktop open **Settings → Models → Add model provider → Custom model API**.
3. Enter `http://127.0.0.1:8794/v1` and choose **OpenAI Chat Completions**. Leave the API key blank.
4. Select the detected model under **Models in chat**, save and choose it in the chat picker. The local server must be running. Strata’s file picker cannot import the generated pack directory directly.

### Retrying a failed v0.1.0 pack

If Strata reported “an expert tensor is not [*, *, 256] of whole blocks”, use v0.1.2 or later. Run setup in the new release folder and select your **original working folder**, source and quantization. The converter can reuse the downloaded weights and quantized GGUF for the same revision. It writes a separate `trunk-normalized.gguf` for padded tensors. Allow about 36 GB extra for the example and use the filenames in Paths.txt.

## Build and release

With Xcode command line tools and CMake installed, run `./Setup.command` then `./package.sh`. Extract the ZIP in dist and run setup inside the extracted folder before launching. For development in the checkout, copy build-static/bin/llama-quantize to build/bin/llama-quantize.

GitHub Actions tests and compiles on main, pull requests and manual runs. Push a version tag such as `v0.1.3` to publish the ZIP and SHA256SUMS after tests pass.

Adapted from [gguf-to-strata](https://github.com/llbranco/gguf-to-strata) under its [MIT license](gguf-to-strata-LICENSE). Uses [llama.cpp](https://github.com/ggml-org/llama.cpp) for BF16 conversion and quantization and [Strata](https://github.com/Niko1221/Strata) for trunk splitting and BF16-compatible packing. Independent project.
