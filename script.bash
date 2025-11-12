#!/bin/bash

echo "First num: $1"
echo "Second num: $2"
if  [ $1 -gt $2 ]; then
echo "Первое число максимально"
elif [ $2 -gt $1 ]; then
echo "Второе число максимально"
else
echo "Числа равны"
fi
