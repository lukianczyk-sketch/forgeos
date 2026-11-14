#!/bin/bash
# Greenboot required check: fails (so greenboot rolls back) when ForgeOS does not start properly.
exec /usr/bin/python3 -I /usr/lib/forgeos-neverbricks/run.py
