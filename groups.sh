#!/bin/bash
#SBATCH --export=ALL
#SBATCH -p mrcq 
#SBATCH --time=00:01:00
#SBATCH -A Research_Project-MRC190311 
#SBATCH --nodes=1 
#SBATCH --ntasks-per-node=16
#SBATCH --mem=1G
#SBATCH --mail-type=END 
#SBATCH --output=/dev/null
#SBATCH --error=/dev/null
#SBATCH --job-name=groups

groups_output=$(groups)
groups_exit=$?

if [[ $groups_exit -eq 0 ]]; then
    number_of_groups=$(echo "${groups_output}" | wc -w)
    if [[ "${number_of_groups}" -le 10 ]]; then
        exit 1
    else
        exit 0
    fi
else
    exit 2
fi

