#include <stdio.h>
#include <stdlib.h>

void slnp_write_string(char *str)
{
  if (str != NULL) {
    printf("%s\n", str);
  }
}

void slnp_wait_time(unsigned long long t)
{
  (void)t;
}

char *perspec_get_tag(unsigned long long addr)
{
  (void)addr;
  return (char *)0;
}

unsigned long long perspec_get_address_from_handle(unsigned long long hndl)
{
  return hndl;
}

void perspec_end_scenario(void)
{
}

int perspec_atoi(const char *str)
{
  if (str == NULL) {
    return 0;
  }
  return atoi(str);
}

int perspec_itoa(char *out, unsigned int num)
{
  if (out == NULL) {
    return 0;
  }
  return sprintf(out, "%u", num);
}
