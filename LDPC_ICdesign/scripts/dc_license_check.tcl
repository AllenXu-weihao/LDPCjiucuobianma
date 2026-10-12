puts "START"
if {[catch {get_license DC-Expert} msg]} {
  puts "LICENSE_ERR $msg"
} else {
  puts "LICENSE_OK"
}
quit
