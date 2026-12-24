import sys


def main():
    fnin = sys.argv[1]
    fnout = fnin[:-4] + '.bin'
    fin = open(fnin, "r")
    fout = open(fnout, "wb")

    while True:
        l = fin.readline()
        if len(l) == 0:
            break
        if len(l) < 4 or l[0] == '@':
            continue
        w = int(l[0:4], 16)
        b0 = w & 0xff
        b1 = w >> 8
        fout.write(bytes([b0, b1]))

    fin.close()
    fout.close()


if __name__ == '__main__':
    main()
