#!/bin/sh

# Get current location (latitude and longitude)
loc=$(curl -s ipinfo.io | jq -r '.loc')
lat=$(echo "$loc" | cut -d',' -f1)
long=$(echo "$loc" | cut -d',' -f2)

# Fetch current weather in Fahrenheit
weather=$(curl -s "https://api.open-meteo.com/v1/forecast?latitude=$lat&longitude=$long&current=temperature,weathercode&temperature_unit=fahrenheit")

# Extract temperature and weather code
tem=$(echo "$weather" | jq '.current.temperature')
wea=$(echo "$weather" | jq '.current.weathercode')

# Match the WMO weather code to an icon
case $wea in
  0|1) curwea= ;;
  2|3) curwea= ;;
  45|48) curwea= ;;
  51|53|55|56|57) curwea= ;;
  61|63|65|66|67) curwea= ;;
  71|73|75|77|85|86) curwea=󰼶 ;;
  80|81|82) curwea= ;;
  95|96|99) curwea= ;;
  *) curwea=❓ ;;
esac

# Output: icon and temperature (Fahrenheit, plain number)
echo "$curwea $tem"
