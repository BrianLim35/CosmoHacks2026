# Third-party material

| Item | Source | Terms |
|---|---|---|
| Engine, web page template, "Made with Defold" mark | [Defold](https://defold.com/) 1.14.2 | [Defold licence](https://defold.com/license/) |
| Font: Bitstream Vera Sans Mono Bold (`vera_mo_bd.ttf`) | Comes with Defold (`/builtins/fonts`) | Bitstream Vera licence: free to use and embed |
| Test tool: `lupa` | PyPI, tests only, not in the game | MIT |
| Demo video narration: Kokoro-82M, voice `am_fenrir` (or `af_heart` in the alternative version) | [hexgrad/Kokoro-82M](https://huggingface.co/hexgrad/Kokoro-82M), run with [kokoro-onnx](https://github.com/thewh1teagle/kokoro-onnx); video only, not in the game | Apache 2.0 (model), MIT (runner) |

Everything else in the game is made in this repository: the campus is built by code, the sounds by `audio/generate.py`, and the text is written for the game. There are no image files, music, or models from elsewhere.

**Open question for the owners:** the repository has no licence file, so by default others may read the code but have no right to reuse it. Choosing one is their decision.
