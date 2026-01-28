#!/usr/bin/env python3
"""Run a single retrain using the backend AudioService and print metrics.

Usage:
  python tools/run_retrain.py
"""
import sys
import os
import traceback
import json
from datetime import datetime


def main():
    cwd = os.getcwd()
    # Ensure repo root and backend/ are on path so imports like `utils.*` resolve
    if cwd not in sys.path:
        sys.path.insert(0, cwd)
    backend_path = os.path.join(cwd, 'backend')
    if backend_path not in sys.path:
        sys.path.insert(0, backend_path)

    try:
        from backend.services.audio_service import AudioService
    except Exception as e:
        print('ERROR: no se pudo importar AudioService:', e)
        traceback.print_exc()
        return 2

    try:
        svc = AudioService()
    except Exception as e:
        print('ERROR: no se pudo instanciar AudioService:', e)
        traceback.print_exc()
        return 3

    try:
        print('Reentrenamiento iniciado en', datetime.now().isoformat())
        try:
            stats_before = svc.get_training_stats()
        except Exception:
            stats_before = None
        print('Estadísticas antes:', json.dumps(stats_before, default=str, indent=2))

        # Call retrain
        retrain_result = None
        try:
            retrain_result = svc.retrain_model()
        except Exception as e:
            print('ERROR durante retrain_model():', e)
            traceback.print_exc()

        print('Resultado del reentrenamiento:', retrain_result)

        try:
            stats_after = svc.get_training_stats()
        except Exception:
            stats_after = None
        print('Estadísticas después:', json.dumps(stats_after, default=str, indent=2))

        print('Reentrenamiento finalizado en', datetime.now().isoformat())
        return 0

    except Exception as e:
        print('Error inesperado ejecutando reentrenamiento:', e)
        traceback.print_exc()
        return 4


if __name__ == '__main__':
    sys.exit(main())
