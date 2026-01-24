# load packages ----
library(tidyverse)
library(nuwbb)

# load data ----
practice_data <- read_csv("practice_dashboard/practice_data.csv")

play_efficiency <- get_play_efficiency(df = practice_data)

## output table ----
play_efficiency %>%
  arrange(desc(PPP)) %>%
  filter(POSS >= 10) %>%
  gt() %>%
  data_color(
    columns = c(PPP, `FG%`, `3P%`, `3PR`, `AST %`),
    colors = scales::col_numeric(palette = c("darkred", "white", "darkgreen"), domain = NULL)) %>%
  data_color(
    columns = c(`TO%`),
    colors = scales::col_numeric(palette = c("darkgreen", "white", "darkred"), domain = NULL))
  

# to do:
# 1. fix fg% formatting
# 2. change name spacing of ast %
# 3. add better names, footnotes, label formatting