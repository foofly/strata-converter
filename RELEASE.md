## Strata Converter 0.1.3 for Apple silicon

- Select the Metal expert cache during conversion or when loading an existing pack. The app detects unified memory and recommends 7 GB on 24 GB Macs and Auto elsewhere.
- New launchers use direct PLE reads. **Load model…** prepares a fresh launcher for v0.1.2 packs without rewriting the original launcher or model weights.
- On one 24 GB M4, the user reported 7.7 tok/s before tuning and 21.2 tok/s over 251 output tokens afterwards. Results depend on the prompt, cache and memory pressure.

Extract the ZIP, run **Setup.command** and open **Strata Converter.app**. Requires macOS 14+, Git and Python 3.14. Ad hoc signed and not notarized.

For Strata desktop, start the model, then go to **Settings → Models → Add model provider → Custom model API**. Use `http://127.0.0.1:8794/v1`, select **OpenAI Chat Completions**, leave the API key blank and select the model. Press Control-C in Terminal before switching models.
