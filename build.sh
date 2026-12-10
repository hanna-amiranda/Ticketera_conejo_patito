#!/usr/bin/env bash
# Comando de build para Render (o cualquier hosting con Python).
set -o errexit

pip install -r requirements.txt

python manage.py collectstatic --noinput
python manage.py migrate --noinput
