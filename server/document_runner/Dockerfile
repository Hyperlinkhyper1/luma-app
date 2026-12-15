# The document runner: builds and draws the Office files of the Excel,
# PowerPoint and Word benchmarks (see README.md here and the document-runner
# service in docker-compose.yml).
#
# Everything is installed while the image builds; the running container has
# no network and a read-only filesystem.
FROM python:3.13-slim-trixie

# Carlito and Caladea stand in for Calibri and Cambria, Liberation for
# Arial, Times New Roman and Courier New: same widths, so pages break where
# they would in Office.
RUN apt-get update \
    && apt-get install -y --no-install-recommends \
       libreoffice-calc-nogui libreoffice-impress-nogui libreoffice-writer-nogui \
       poppler-utils fontconfig \
       fonts-crosextra-carlito fonts-crosextra-caladea fonts-liberation \
       fonts-dejavu-core fonts-noto-color-emoji \
    && rm -rf /var/lib/apt/lists/*

COPY requirements.txt /app/requirements.txt
RUN pip install --no-cache-dir -r /app/requirements.txt \
    && groupadd --gid 10030 docs \
    && useradd --uid 10030 --gid docs --no-create-home --shell /bin/sh docs \
    && mkdir -p /control /work
COPY lo-profile/ /app/lo-profile/
COPY runner.py luma_tools.py /app/
RUN chmod -R a+rX /app

# Root, but only with SETUID/SETGID (to become the docs user) and CHOWN (to
# hand it its folder); see the compose file. Scripts never run as root.
CMD ["python", "-I", "-B", "-u", "/app/runner.py"]
