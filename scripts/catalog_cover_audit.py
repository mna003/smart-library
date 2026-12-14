#!/usr/bin/env python3
"""Compatibility entry point for the resumable, cached cover audit."""
import sys

from catalog_cover_tools import main

if __name__ == '__main__':
    sys.argv = [sys.argv[0], 'audit', '--limit', '0', *sys.argv[1:]]
    main()
