
# PrintDesk Photo Studio — Background Removal Compatibility & Offline Setup

## Compatibility Inspection of `xweet-bg-web`

1. **How `xweet-bg-web` Works**:
   - `xweet-bg-web/src/app/worker.ts` executes `@huggingface/transformers` (`4.3.2`) running **`briaai/RMBG-1.4` (quantized `q8`, ~44 MB ONNX model)** inside a browser Web Worker (`WebGPU` / `ort-wasm-simd-threaded.wasm`).
   - Browser Web Workers rely on DOM/Web APIs (`Blob`, `URL.createObjectURL`, `navigator.gpu`, `createImageBitmap`, and browser IndexedDB caching) that do not execute natively in Dart, and the `.onnx` model weights are not committed in `xweet-bg-web` (they are downloaded on demand from Hugging Face CDN).
2. **How PrintDesk Integrates the Engine Natively & Offline-First**:
   - PrintDesk embeds **`flutter_onnxruntime` (ONNX Runtime 1.28.0 C++ x64)** via `RmbgOnnxEngine` and ports `xweet-bg-web`'s exact optimizations directly to non-blocking Dart Isolates:
     - **Inference Pipeline**: `1024 × 1024` linear resize, `1/255` rescale, `mean = 0.5` normalization (`NCHW Float32List`), CPU execution capped at `intraOpNumThreads: 2` for low-spec Windows PCs, and full-resolution mask resizing onto the original unscaled portrait RGBA buffer.
     - **Edge Color Decontamination (`defringeRgba`)**: Ported from `xweet-bg-web/src/lib/image-utils.ts` (`defringeCanvas`) to remove background color bleed along semi-transparent hair and shoulder edges (`alpha 5..234`).
     - **Auto Portrait Framing (`analyzePortraitFromAlpha`)**: Ported from `xweet-bg-web/src/lib/image-utils.ts` (`analyzePortraitForPassport`) for cranium/shoulder silhouette detection (~10% headroom, ~60% head height), paired with a lightweight YCbCr fallback (`analyzeOpaquePortrait`) for unmasked photos.
     - **Optimal Sheet Packing (`PassportLayoutPlanner`)**: Ported from `xweet-bg-web/src/lib/passport-layout.ts` (`computeOptimalSheetPlan`) supporting `4×6`, `5×7`, `A4`, `Letter`, `A5`, custom mm dimensions, upright + rotated tile packing, cutting guides, and reusable offcut calculation.

## Known Integration Limitations (Honest Reporting)

- **One-Time Model Setup (`rmbg-1.4-q8.onnx`)**: PrintDesk does not bundle the ~42.3 MB `briaai/RMBG-1.4` (`model_quantized.onnx`) weights inside the installer binary. In **Photo Studio**, when the model is missing you can either click **Download Model (~42 MB)** (fetches `https://huggingface.co/briaai/RMBG-1.4/resolve/main/onnx/model_quantized.onnx` once into local AppSupport storage) or click **Locate .onnx Model** to import a file from USB/disk. Once stored locally, all inference runs 100% offline. When absent, Photo Studio reports `Offline Model Required` and does not simulate background removal.
- **CPU Inference on Low-Spec PCs**: Execution uses ONNX Runtime's CPU provider (`intraOpNumThreads: 2`) rather than WebGPU to maximize compatibility across older Windows GPUs/drivers; on older dual-core CPUs, one `1024×1024` segmentation takes a few seconds inside a background thread while the UI remains responsive.
- **HEIC Decoding**: Unlike `xweet-bg-web`'s browser `libheif-js` WASM decoder, Photo Studio currently supports `JPG`, `JPEG`, `PNG`, `WEBP`, and `BMP` offline.
