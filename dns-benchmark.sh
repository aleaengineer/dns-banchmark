#!/bin/bash
# =============================================
# ISP DNS Benchmark Tool + Graph
# By Ale & ChatGPT
# =============================================

# --- COLORS ---
RED='\033[1;31m'
GREEN='\033[1;32m'
YELLOW='\033[1;33m'
BLUE='\033[1;34m'
NC='\033[0m' # No Color

# --- CONFIG ---
OUTPUT_DIR="./benchmark_results"
mkdir -p "$OUTPUT_DIR"

# --- BANNER ---
echo -e "${BLUE}"
echo "============================================="
echo "       ISP DNS Benchmark Tool + Graph"
echo "============================================="
echo -e "${NC}"

# --- CHECK dnsperf ---
if ! command -v dnsperf &> /dev/null; then
    echo -e "${RED}[!] dnsperf tidak ditemukan.${NC}"
    echo "    Install dengan: sudo apt update && sudo apt install dnsperf -y"
    exit 1
fi

# --- CHECK gnuplot ---
if ! command -v gnuplot &> /dev/null; then
    echo -e "${RED}[!] gnuplot tidak ditemukan.${NC}"
    echo "    Install dengan: sudo apt update && sudo apt install gnuplot -y"
    exit 1
fi

# --- INPUT SERVER ---
read -p "Masukkan IP Knot Resolver [default: 192.168.1.10]: " SERVER_IP
SERVER_IP=${SERVER_IP:-192.168.1.10}

# --- PILIH MODE ---
echo -e "\n${YELLOW}Pilih mode uji benchmark:${NC}"
echo "1) Jumlah query tertentu"
echo "2) Berdasarkan durasi (detik)"
read -p "Pilihan [1/2]: " MODE

# --- INPUT ---
if [[ $MODE == "1" ]]; then
    read -p "Masukkan jumlah query (default: 2000): " TOTAL_QUERIES
    TOTAL_QUERIES=${TOTAL_QUERIES:-2000}
elif [[ $MODE == "2" ]]; then
    read -p "Masukkan durasi dalam detik (default: 30): " DURATION
    DURATION=${DURATION:-30}
else
    echo -e "${RED}[!] Pilihan tidak valid.${NC}"
    exit 1
fi

# --- QUERY FILE ---
read -p "Gunakan file query custom? (y/n) [default: n]: " USE_CUSTOM
USE_CUSTOM=${USE_CUSTOM:-n}

if [[ $USE_CUSTOM == "y" ]]; then
    read -p "Masukkan path file query (misal: queries.txt): " QUERY_FILE
    if [[ ! -f "$QUERY_FILE" ]]; then
        echo -e "${RED}[!] File query tidak ditemukan.${NC}"
        exit 1
    fi
else
    QUERY_FILE="./queries_auto.txt"
    echo "[*] Membuat query otomatis di $QUERY_FILE"
    > "$QUERY_FILE"
    for i in $(seq 1 5000); do
        RAND=$(tr -dc a-z0-9 </dev/urandom | head -c 8)
        TLD=$(shuf -n1 <<< "com net org id io co")
        echo "${RAND}.${TLD} A" >> "$QUERY_FILE"
    done
fi

# --- OUTPUT FILE ---
TIMESTAMP=$(date +"%Y%m%d-%H%M%S")
RAW_LOG="${OUTPUT_DIR}/dnsperf_raw_${TIMESTAMP}.log"
DATA_FILE="${OUTPUT_DIR}/dnsperf_data_${TIMESTAMP}.dat"
PNG_FILE="${OUTPUT_DIR}/dnsperf_graph_${TIMESTAMP}.png"

# --- RUN BENCHMARK ---
echo -e "\n${GREEN}[*] Menjalankan benchmark...${NC}"
echo -e "Server     : ${BLUE}$SERVER_IP${NC}"
echo -e "Query File : ${BLUE}$QUERY_FILE${NC}"
echo -e "Output Log : ${BLUE}$RAW_LOG${NC}"
echo "---------------------------------------------"

if [[ $MODE == "1" ]]; then
    dnsperf -s "$SERVER_IP" -d "$QUERY_FILE" -n "$TOTAL_QUERIES" | tee "$RAW_LOG"
else
    dnsperf -s "$SERVER_IP" -d "$QUERY_FILE" -l "$DURATION" | tee "$RAW_LOG"
fi

# --- PARSE DATA UNTUK GRAFIK ---
echo "[*] Memproses hasil benchmark..."
grep "Queries per second" "$RAW_LOG" > /dev/null
if [[ $? -ne 0 ]]; then
    echo -e "${RED}[!] Tidak ada data QPS ditemukan.${NC}"
    exit 1
fi

# Simulasi data time-series dari output dnsperf
awk '/Results:/ {t=0}
     /Queries per second:/ {qps=$4; print t, qps; t+=1}' "$RAW_LOG" > "$DATA_FILE"

# --- GENERATE GRAPH ---
gnuplot <<EOF
set terminal png size 1000,600
set output "$PNG_FILE"
set title "DNS Benchmark - $SERVER_IP"
set xlabel "Waktu (s)"
set ylabel "Queries Per Second (QPS)"
set grid
set style data linespoints
plot "$DATA_FILE" using 1:2 title "QPS" lt rgb "blue" lw 2 pt 7
EOF

# --- RINGKASAN ---
echo -e "\n${YELLOW}Ringkasan Hasil Benchmark:${NC}"
grep -E "Queries sent:|Queries completed:|Lost:|Queries per second:|Average Latency" "$RAW_LOG" | sed 's/^/ - /'

echo -e "\n${GREEN}[+] Benchmark selesai!${NC}"
echo -e "Log    : ${BLUE}$RAW_LOG${NC}"
echo -e "Data   : ${BLUE}$DATA_FILE${NC}"
echo -e "Grafik : ${BLUE}$PNG_FILE${NC}"
