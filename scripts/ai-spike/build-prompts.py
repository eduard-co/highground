#!/usr/bin/env python3
"""Week 1 AI spike: writes prompts/ (instructions, schema, one file per prompt) for run-cloud.sh,
so that script needs nothing but Apple's own zsh and fm."""
import json, os, re, subprocess
HERE = os.path.dirname(os.path.abspath(__file__))
OUT = os.path.join(HERE, "prompts"); os.makedirs(OUT, exist_ok=True)
def write(name, text): open(os.path.join(OUT, name), "w").write(text)
swift = open(os.path.join(HERE, "run-on-device.swift")).read()
write("instructions.txt", re.search(r'let instructions = """\n(.*?)\n"""', swift, re.S).group(1))
write("schema.json", subprocess.run(["fm", "schema", "object", "--name", "CoachReview",
    "--string", "summary", "--description", "One or two sentences on what decided the match for this player",
    "--string", "strengths", "--array", "--description", "Exactly 2: what went well, each backed by a number from the data",
    "--string", "mistakes", "--array", "--description", "Exactly 2: what to fix, each backed by a number or time from the data",
    "--string", "actionItems", "--array", "--description", "Exactly 3: specific things to do next match, each fixing one of the mistakes"],
    capture_output=True, text=True, check=True).stdout)
for c in json.load(open(os.path.join(HERE, "cases.json"))):
    base = "Match data:\n" + "\n".join("- " + f for f in c["facts"])
    found = "\n\nWhat the analysis found, most important first. Base the review on these:\n" + "\n".join("- " + f for f in c["findings"])
    write(f"{c['id']}.facts.txt", base + "\n\nReview this match.")
    write(f"{c['id']}.findings.txt", base + found + "\n\nReview this match.")
