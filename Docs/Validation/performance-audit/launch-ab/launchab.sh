#!/bin/zsh
# Traces app launches with Instruments' Time Profiler and prints, per launch, the time from the
# process's first sample to the "First Scripture laid out" signpost, and from "Reader load" to it.
# Usage: launchab.sh <simulator-udid> <path to BibleReader.app> <label> <runs> <output dir>
# Interleave labels (before/after) across rounds; discard the first launch after an install,
# which pays a cold-cache penalty.
udid=$1; app=$2; label=$3; runs=${4:-3}; out=${5:-.}
here=${0:A:h}
mkdir -p $out
xcrun simctl install $udid $app
for i in $(seq 1 $runs); do
  xcrun simctl terminate $udid dev.kpierre.bible 2>/dev/null
  sleep 1
  trace=$out/la-$label-$i.trace
  rm -rf $trace
  xcrun xctrace record --template 'Time Profiler' --device $udid --time-limit 7s --output $trace --launch -- dev.kpierre.bible >/dev/null 2>&1
  xcrun xctrace export --input $trace --xpath '/trace-toc/run[@number="1"]/data/table[@schema="os-signpost"]' > $out/la-$label-$i-sp.xml 2>/dev/null
  xcrun xctrace export --input $trace --xpath '/trace-toc/run[@number="1"]/data/table[@schema="time-profile"]' > $out/la-$label-$i-tp.xml 2>/dev/null
  python3 -I $here/launchparse.py $out/la-$label-$i-sp.xml $out/la-$label-$i-tp.xml $label
done
