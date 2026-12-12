total=0
for ((i=1; i<=4; ++i)); do
  (( total += i * i ))
done
printf '%d\n' "$total"
