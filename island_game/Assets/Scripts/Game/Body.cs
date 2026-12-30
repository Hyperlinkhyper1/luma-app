using Heirloom.World;
using UnityEngine;

namespace Heirloom.Game
{
    /// <summary>Keeps a round place taken where somebody stands or walks, so the player goes around them.</summary>
    public sealed class Body : MonoBehaviour
    {
        const float Size = .27f;
        Field.Obstacle place;

        public static void Give(Puppet to, Field field)
        {
            var body = to.gameObject.AddComponent<Body>();
            body.place = field.Round(new Vector2(to.transform.position.x, to.transform.position.z), Size);
        }

        void Update() => place.at = new Vector2(transform.position.x, transform.position.z);
        void OnEnable() { if (place != null) place.gone = false; }
        void OnDisable() { if (place != null) place.gone = true; }
    }
}
