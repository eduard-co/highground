#!/bin/zsh
# Week 1 AI spike: same matches through Apple's cloud model, via Apple's fm tool.
# Run it by hand in the Terminal app; fm refuses the cloud model elsewhere.
# fm also refuses when Python starts it or when its error output goes to a file,
# so this is plain zsh and errors are left on screen. Run build-prompts.py first.
# Usage: /bin/zsh run-cloud.sh [pcc|system] [limit]   (both only for testing this script)
cd "${0:A:h}" || exit 1
model=${1:-pcc} limit=${2:-20}
out=results-$model; /bin/mkdir -p $out; /bin/rm -f $out/*.(json|err|txt)(N)
failures=0 n=0 saved=0
for prompt in prompts/*.(facts|findings).txt; do
  for run in greedy sample1; do
    (( n++ >= limit )) && break 2
    name=${${prompt:t}%.txt}.$run
    flags=(); [[ $run == greedy ]] && flags=(--greedy)
    if /usr/bin/fm respond --model $model --no-stream --schema prompts/schema.json \
         -i "$(<prompts/instructions.txt)" $flags "$(<$prompt)" >$out/$name.json; then
      failures=0; (( ++saved )); print "$n/$limit $name ok"
    else
      /bin/rm -f $out/$name.json; print "$n/$limit $name FAILED"
      (( ++failures == 2 || saved == 0 )) && { print "Stopped."; exit 1 }
    fi
  done
done
print "Finished: $saved of $limit reviews saved."
