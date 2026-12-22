;; my-little-llama configuration (data-only Scheme S-expression)
;; Default location: $XDG_CONFIG_HOME/my-little-llama/config.scm
;;                   or $HOME/.config/my-little-llama/config.scm
((version . 1)
 (binary . "llama-server")
 (hf-binary . "hf")
 (auto-update . #t)
 (ld-library-paths . ("$HOME/.local/lib"))

 (server
  (host . "0.0.0.0")
  (port . 8000)
  (timeout . 600)
  (metrics . #t)
  (no-webui . #t))

 (router
  (models-max . 1)
  (sleep-idle-seconds . 600))

 (defaults
  (device . "ROCm0,ROCm1")
  (split-mode . "layer")
  (tensor-split . "1,1")
  (fit . "off")
  (load-mode . "dio")
  (threads . 8)
  (parallel . 1)
  (n-gpu-layers . 999)
  (flash-attn . "on")
  (cache-ram . 4096)
  (jinja . #t))

 (models
  ("gemma-4-26b-a4b"
   (hf-repo . "unsloth/gemma-4-26B-A4B-it-GGUF")
   (hf-ref . "main")
   (model-file . "gemma-4-26B-A4B-it-UD-Q8_K_XL.gguf")
   (mmproj-file . "mmproj-F16.gguf")
   (model-draft-file . "MTP/mtp-gemma-4-26B-A4B-it-Q8_0.gguf")
   (alias . "gemma-4-26b-a4b")
   (options
    ;; Multi-Token Prediction (MTP) speculative decoding
    (spec-type . "draft-mtp")
    (spec-draft-n-max . 2)
    (ubatch-size . 512)
    (cache-type-k . "f16")
    (cache-type-v . "f16")
    (ctx-size . 262144)
    (temp . 1.0)
    (top-p . 0.95)
    (top-k . 64)
    (min-p . 0.0)
    (repeat-penalty . 1.0)))

  ("gemma-4-31b"
   (hf-repo . "unsloth/gemma-4-31B-it-GGUF")
   (hf-ref . "main")
   (model-file . "gemma-4-31B-it-UD-Q8_K_XL.gguf")
   (mmproj-file . "mmproj-F16.gguf")
   (model-draft-file . "MTP/mtp-gemma-4-31B-it-Q8_0.gguf")
   (alias . "gemma-4-31b")
   (options
    ;; Multi-Token Prediction (MTP) speculative decoding
    (spec-type . "draft-mtp")
    (spec-draft-n-max . 2)
    (ubatch-size . 512)
    (cache-type-k . "f16")
    (cache-type-v . "q8_0")
    (ctx-size . 196608)
    (cache-ram . #f) ; defaults의 cache-ram 해제
    (temp . 1.0)
    (top-p . 0.95)
    (top-k . 64)
    (min-p . 0.0)
    (repeat-penalty . 1.0)))

  ("qwen4-35b-a3b"
   (hf-repo . "unsloth/Qwen4-35B-A3B-GGUF")
   (hf-ref . "main")
   (model-file . "Qwen4-35B-A3B-UD-Q8_K_XL-00001-of-00002.gguf")
   (mmproj-file . "mmproj-F16.gguf")
   (model-draft-file . "MTP/mtp-Qwen4-35B-A3B-Q8_0.gguf")
   (alias . "qwen4-35b-a3b")
   (options
    (image-min-tokens . 1024)
    ;; Layer 2 Engram/PLE (~20.5B) CPU offload
    (override-tensor . ("per_layer_token_embd\\.weight=CPU"))
    ;; Multi-Token Prediction (MTP) speculative decoding
    (spec-type . "draft-mtp")
    (spec-draft-n-max . 2)
    (batch-size . 2048)
    (ubatch-size . 384)
    (flash-attn . "auto")
    (cache-type-k . "f16")
    (cache-type-v . "q8_0")
    (ctx-size . 196608)
    (temp . 1.0)
    (top-p . 0.95)
    (top-k . 20)
    (min-p . 0.0)
    (repeat-penalty . 1.0)
    (reasoning-format . "auto")))

  ("medgemma-2-26b-a4b"
   (hf-repo . "unsloth/medgemma-2-26B-A4B-it-GGUF")
   (hf-ref . "main")
   (model-file . "medgemma-2-26B-A4B-it-UD-Q8_K_XL.gguf")
   (mmproj-file . "mmproj-F16.gguf")
   (alias . "medgemma-2-26b-a4b")
   (options
    ;; High batch/ubatch for 1,120-token 2D medical image inputs (no MTP draft in repo)
    (batch-size . 2048)
    (ubatch-size . 2048)
    (cache-type-k . "f16")
    (cache-type-v . "f16")
    (ctx-size . 131072) ; validated at 128K (Gemma 4 26B A4B base supports up to 256K)
    (temp . 1.0)
    (top-p . 0.95)
    (top-k . 64)
    (min-p . 0.0)
    (repeat-penalty . 1.0)))

  ("muse-glimmer-1.5-30b"
   (hf-repo . "meta-models/Muse-Glimmer-1.5-30B-GGUF")
   (hf-ref . "main")
   (model-file . "Muse-Glimmer-1.5-30B-INT4-Q4_K.gguf")
   (mmproj-file . "mmproj-Muse-Glimmer-1.5-30B-INT4.gguf")
   (model-draft-file . "dflash-Muse-Glimmer-1.5-30B-INT4-Q4_K.gguf")
   (alias . "muse-glimmer-1.5-30b")
   (options
    (image-max-tokens . 4096)
    ;; DFlash-2 block-diffusion speculative decoding
    (spec-type . "draft-dflash")
    (spec-draft-n-max . 15)
    (n-gpu-layers-draft . 999)
    (cache-type-k . "f16")
    (cache-type-v . "f16")
    (ctx-size . 262144)
    (temp . 1.0)
    (top-p . 0.95)
    (top-k . 64)
    (min-p . 0.0)
    (repeat-penalty . 1.0)))))
