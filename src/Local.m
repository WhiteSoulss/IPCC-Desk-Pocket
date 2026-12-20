#include "Base.h"
extern int start_emotional_damage(const char *bind_addr);
extern int stop_emotional_damage(void);
int startLocalService(void){return start_emotional_damage("127.0.0.1:51821");}
void endLocalService(void){(void)stop_emotional_damage();}
