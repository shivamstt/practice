# Project Guidelines

## Overview

This is a Python practice repository focused on learning Python for DevOps and experimenting with the Anthropic Claude API.

## Code Style

- Use Python 3.10+ features
- Follow PEP 8 conventions
- Use type hints for function signatures
- Prefer `pathlib.Path` over `os.path` for file operations
- Use `python-dotenv` for environment variable management

## Architecture

- `python/` — Python scripts, notebooks, and experiments
- `.env` files store secrets locally (never commit them)
- Virtual environment in `.venv/`

## Build and Test

```bash
# Activate virtual environment
source .venv/bin/activate

# Install dependencies
pip install -r requirements.txt

# Run a script
python python/test2.py
```

## Conventions

- Always load environment variables using `dotenv` before accessing them
- Never hardcode API keys or secrets — use environment variables
- Use assertions for required config validation
- Prefer the `Anthropic` client with explicit `base_url` and `api_key` parameters
- Use `.env` file in the `python/` directory for API configuration
