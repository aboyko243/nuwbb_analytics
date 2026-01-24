# load packages ----
library(tidyverse)
library(nuwbb)
library(sf)

# load data ----
practice_data <- read_csv("practice_dashboard/practice_data.csv")

get_shot_locations(df = practice_data) %>% view() # need to filter Row == 'Shot'


casey_shots <- get_shot_locations(df = practice_data) %>%
  filter(player == "Casey Harter")  # represents filter required in dashboard
  
 
casey_shots %>% make_shot_plot()
  
# to fix:
# 1. top of court is cut off
# 2. reformat color coding system
# 3. make sure function name and script name match