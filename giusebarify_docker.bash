#!/usr/bin/env bash

set -e # fail on errors

docker_image=$1

mkdir -p /tmp/docker_tmp
cd /tmp/docker_tmp
touch Dockerfile

echo "FROM $docker_image" > Dockerfile
echo "RUN sudo apt-get update && sudo apt-get install -y nano git \
      gnome-icon-theme && \
      cd /home/user/ && \
      git clone https://github.com/giusebar/giusebar-bash-config && \
      chown user:user giusebar-bash-config" >> Dockerfile

docker build --tag "$docker_image-giusebar" .

cd
rm -rf /tmp/docker_tmp
