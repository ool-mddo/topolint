# development / test environment (same base image as netomox-exp)
FROM ruby:3.4.12-slim

RUN apt-get update \
  && apt-get install -y --no-install-recommends build-essential git libyang3-tools \
  && rm -rf /var/lib/apt/lists/* \
  && gem install --no-document json -v '>= 2.13'

WORKDIR /topolint
