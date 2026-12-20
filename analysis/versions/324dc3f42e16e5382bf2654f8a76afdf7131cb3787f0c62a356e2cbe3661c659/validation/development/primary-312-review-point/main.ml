let save path password = let ch = open_out path in output_string ch password; close_out ch
