# all five at once, one process each
cd "$(dirname "$0")"; export NODE_PATH=$(npm root -g); for n in ${W:-cave prison space egypt wood}; do timeout 150 node build.js $n $1 & done; wait
