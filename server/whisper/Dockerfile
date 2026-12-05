# The Assistant's voice typing worker: openai/whisper-large-v3-turbo on the
# CPU through faster-whisper (CTranslate2, int8).
#
# The model is downloaded and converted while the image builds, so the
# running container needs no internet: it sits on an internal-only compose
# network that only luma-sync can reach.
#
# Bookworm, not the default trixie: trixie's glibc 2.41 refuses to load
# ctranslate2 4.5.0's library, which asks for an executable stack.

FROM python:3.12-slim-bookworm AS convert
ARG WHISPER_MODEL=openai/whisper-large-v3-turbo
RUN pip install --no-cache-dir \
        --extra-index-url https://download.pytorch.org/whl/cpu \
        torch==2.5.1 transformers==4.47.1 ctranslate2==4.5.0 \
        huggingface_hub==0.27.1
RUN ct2-transformers-converter --model "${WHISPER_MODEL}" \
        --output_dir /models/whisper \
        --copy_files tokenizer.json preprocessor_config.json \
        --quantization int8 \
    && rm -rf /root/.cache/huggingface

FROM python:3.12-slim-bookworm
RUN pip install --no-cache-dir faster-whisper==1.1.1 ctranslate2==4.5.0 \
    && groupadd --gid 10002 whisper \
    && useradd --uid 10002 --gid whisper --no-create-home whisper
COPY --from=convert /models/whisper /models/whisper
COPY whisper/worker.py /app/worker.py
ENV HF_HUB_OFFLINE=1 \
    HOME=/tmp \
    WHISPER_MODEL_DIR=/models/whisper \
    WHISPER_PORT=8090
USER whisper
EXPOSE 8090
CMD ["python", "-u", "/app/worker.py"]
