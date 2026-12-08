

rm(list = ls())
gc()


# libraries -------

library(data.table)
library(stringr)


# load data -------

m1 = "analysis_1/metadata.txt" |> fread()
m2 = "analysis_2/metadata.txt" |> fread()

c1 = "analysis_1/unnormalized_copy.subtype.txt" |> fread(sep = "\t")
c2 = "analysis_2/unnormalized_copy.subtype.txt" |> fread(sep = "\t")

n1 = "analysis_1/unnormalized_count.subtype.txt" |> fread(sep = "\t")
n2 = "analysis_2/unnormalized_count.subtype.txt" |> fread(sep = "\t")


# wide -> long -------

c1 = c1 |> melt(id.vars = "subtype", variable.name = "sample", value.name = "copy")
c2 = c2 |> melt(id.vars = "subtype", variable.name = "sample", value.name = "copy")

n1 = n1 |> melt(id.vars = "subtype", variable.name = "sample", value.name = "count")
n2 = n2 |> melt(id.vars = "subtype", variable.name = "sample", value.name = "count")


# clean sample names ------

m1$sample = m1$sample |> str_remove("(_S[0-9]+)?_L[0-9]+_clean$")
m2$sample = m2$sample |> str_remove("(_S[0-9]+)?_L[0-9]+_clean$")

c1$sample = c1$sample |> as.character() |> str_remove("(_S[0-9]+)?_L[0-9]+_clean$")
c2$sample = c2$sample |> as.character() |> str_remove("(_S[0-9]+)?_L[0-9]+_clean$")

n1$sample = n1$sample |> as.character() |> str_remove("(_S[0-9]+)?_L[0-9]+_clean$")
n2$sample = n2$sample |> as.character() |> str_remove("(_S[0-9]+)?_L[0-9]+_clean$")



# merge copy + count per run -------

r1 = merge(c1, n1, by = c("subtype", "sample"))
r2 = merge(c2, n2, by = c("subtype", "sample"))

r1$run = "run1"
r2$run = "run2"

runs = rbind(r1, r2)


# metadata of both runs -------

m1$run = "run1"
m2$run = "run2"

meta = rbind(m1, m2)



# normalize per run -------

runs = merge(runs, meta, by = c("sample", "run"))

runs[, per_cell := copy / nCell]
runs[, per_16S  := copy / n16S]
runs[, ppm      := count / nRead * 1e6]


# pool runs -------

pooled = runs[, .(copy = sum(copy), count = sum(count)), by = .(subtype, sample)]

meta_pooled = meta[, .(nRead = sum(nRead), n16S = sum(n16S), nCell = sum(nCell)), by = sample]

pooled = merge(pooled, meta_pooled, by = "sample")

pooled[, per_cell := copy / nCell]
pooled[, per_16S  := copy / n16S]
pooled[, ppm      := count / nRead * 1e6]


# final table -------

final = pooled[, .(subtype, count, copy, per_cell, per_16S, ppm)]
final = final[order(-per_cell)]

fwrite(final, "pooled_subtype.tsv", sep = "\t")





# merged run (ARGs-OAP on merged FASTQ) -------

mm = "merge_1_2/metadata.txt" |> fread()
cm = "merge_1_2/unnormalized_copy.subtype.txt" |> fread(sep = "\t")
nm = "merge_1_2/unnormalized_count.subtype.txt" |> fread(sep = "\t")

cm = cm |> melt(id.vars = "subtype", variable.name = "sample", value.name = "copy")
nm = nm |> melt(id.vars = "subtype", variable.name = "sample", value.name = "count")

mm$sample = mm$sample |> str_remove("(_S[0-9]+)?(_L[0-9]+)?_clean$")
cm$sample = cm$sample |> as.character() |> str_remove("(_S[0-9]+)?(_L[0-9]+)?_clean$")
nm$sample = nm$sample |> as.character() |> str_remove("(_S[0-9]+)?(_L[0-9]+)?_clean$")

merged = merge(cm, nm, by = c("subtype", "sample"))
merged = merge(merged, mm, by = "sample")

merged[, per_cell := copy / nCell]
merged[, per_16S  := copy / n16S]
merged[, ppm      := count / nRead * 1e6]


# compare denominators -------
# should be identical
rbind(meta_pooled[, .(source = "pooled", nRead, n16S, nCell)],
      mm[,          .(source = "merged", nRead, n16S, nCell)])



# compare per gene -------

cmp = merge(
    pooled[, .(subtype, sample, count_pooled = count, per_cell_pooled = per_cell)],
    merged[, .(subtype, sample, count_merged = count, per_cell_merged = per_cell)],
    by = c("subtype", "sample"), all = TRUE
)

setnafill(cmp, fill = 0, cols = c("count_pooled", "per_cell_pooled",
                                  "count_merged", "per_cell_merged"))

cmp[, diff := per_cell_merged - per_cell_pooled]

# how well do they agree?
# expected: cor = 1, max diff ~0
cor(cmp$per_cell_pooled, cmp$per_cell_merged)
max(abs(cmp$diff))

# genes with different read counts (tolerance for fractional counts) -> expected empty
cmp[count_pooled != count_merged]

# IMP
cmp[str_detect(subtype, "IMP")]

# plot: points should lie on the diagonal
plot(cmp$per_cell_pooled, cmp$per_cell_merged,
     xlab = "pooled (run1 + run2)", ylab = "merged FASTQ")
abline(0, 1, col = "red")

