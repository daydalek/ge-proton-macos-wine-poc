#include "wine_gdi_exclusions.h"
#include <assert.h>
int main(void) {
 struct wgdi_exclusions mask;
 assert(wgdi_parse_exclusions(NULL,&mask) && !mask.count);
 assert(wgdi_parse_exclusions(" 0,520,1280,200 ; 10,10,100,30 ",&mask) && mask.count==2);
 assert(wgdi_excluded_window(&mask,0,600,256,100));
 assert(!wgdi_excluded_window(&mask,0,500,256,100));
 const char *bad[]={"-1,0,10,10","0,0,0,1","0,0,1","0,0,1,1junk","8190,0,10,10","999999999999999999999999,0,1,1","0,0,1,1;bad"};
 for (unsigned i=0;i<sizeof(bad)/sizeof(*bad);++i) {
  assert(!wgdi_parse_exclusions(bad[i],&mask) && !mask.count);
 }
}
